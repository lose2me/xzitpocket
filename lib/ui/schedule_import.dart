import 'package:flutter/foundation.dart' show compute;
import '../data/import_target.dart';
import '../data/network.dart';
import '../data/schedule_document.dart';
import '../data/share.dart';
import '../data/third_party.dart';
import '../domain/schedule.dart';
import '../domain/messages.dart';
import 'card_overlay.dart';
import 'kit.dart';
import 'operation.dart';

ScheduleDocument _parse((String, Schedule) input) =>
    ScheduleDocument.parse(input.$1, input.$2);

ScheduleDocument _fromCode((String, Schedule, bool, Messages) input) {
  final (raw, base, star, labels) = input;
  return star
      ? ScheduleDocument(ThirdParty.starLink(raw, base, labels: labels))
      : ScheduleDocument.shared(raw, base, fallbackName: labels.tr('分享的课表'));
}

Schedule importDefaults(Schedule current) => Schedule(
  start: current.start,
  weeks: current.weeks,
  routine: current.routine,
);

Future<ScheduleDocument> _readDocument(BuildContext context, String text) =>
    compute(_parse, (
      text,
      importDefaults(context.read.schedule),
    ), debugLabel: 'Parse timetable');

Future<void> openScheduleDocument(BuildContext context, String text) async {
  final document = await _readDocument(context, text);
  if (context.mounted) await confirmScheduleImport(context, document);
}

bool canShowHomePrompt(BuildContext context) {
  final model = context.read;
  final state = WidgetsBinding.instance.lifecycleState;
  return (state == null || state == AppLifecycleState.resumed) &&
      ModalRoute.isCurrentOf(context) != false &&
      model.onboarded &&
      model.session.active &&
      model.saveError == null;
}

/// The OS retains the file grant until Home is ready to consume it. If a
/// page opens during parsing, hold the preview until it is safe to ask.
class IncomingSchedulePrompt {
  ScheduleDocument? _preview;
  bool _requested = false;
  bool _busy = false;
  bool get pending => _requested || _preview != null;
  bool get busy => _busy;
  void request() {
    _preview = null;
    _requested = true;
  }

  Future<void> present(BuildContext context) async {
    if (!pending || _busy || !canShowHomePrompt(context)) return;
    _busy = true;
    try {
      if (_requested) {
        _requested = false;
        final raw = await context.read.device.takeScheduleDocument();
        if (raw == null || !context.mounted) return;
        final document = await _readDocument(context, raw);
        // A more recent selection supersedes this preview.
        if (_requested) return;
        _preview = document;
      }
      if (!context.mounted || !canShowHomePrompt(context)) return;
      final document = _preview!;
      _preview = null;
      await confirmScheduleImport(context, document);
    } on Exception catch (error) {
      if (context.mounted) context.toast(messageFor(error));
    } finally {
      _busy = false;
    }
  }
}

typedef _Destination = ({String name, ImportTarget? overwrite});

Future<void> confirmScheduleImport(
  BuildContext context,
  ScheduleDocument document, {
  String? source,
}) async {
  final app = context.read;
  final initial = document.calendar != null
      ? context.tr('ICS导入课表')
      : source != null &&
            const {'星链导入课表', 'WakeUp导入课表'}.contains(document.preview.name)
      ? context.tr(document.preview.name)
      : document.preview.name;
  var name = initial;
  late final RawDialogRoute<_Destination> route;
  final choice = await showCardOverlay<_Destination>(
    context,
    (c) => StatefulBuilder(
      builder: (c, update) {
        final conflict = c.model.library.schedules
            .where((s) => s.name == name)
            .firstOrNull;
        final summary = conflict != null
            ? c.fmt('已存在同名课表「%s」\n确定导入将覆盖它的课程与作息', [name])
            : source == null
            ? c.fmt('是否导入课表「%s」？\n确定导入将创建一个新的课表', [name])
            : c.fmt('是否导入「%s」课表？\n共 %d 门课程，将创建新课表', [
                c.tr(source),
                document.preview.courseCount,
              ]);
        return DialogPanel(
          title: c.tr('导入课表'),
          summary: summary,
          children: [
            gap,
            NexioTextField(
              inDialog: true,
              label: c.tr('课表名称'),
              initialValue: initial,
              autofocus: true,
              maxLength: 80,
              textInputAction: TextInputAction.done,
              onChanged: (value) => update(() => name = value.trim()),
            ),
            SheetActions(
              name.isEmpty
                  ? null
                  : () => Navigator.pop(c, (
                      name: name,
                      overwrite: conflict == null
                          ? null
                          : ImportTarget(conflict),
                    )),
              top: 16,
              ok: conflict == null ? '确定导入' : '覆盖导入',
            ),
          ],
        );
      },
    ),
    onPushed: (r) => route = r,
  );
  await route.completed;
  if (choice == null || !context.mounted) return;
  final previous = choice.overwrite;
  final result = previous == null
      ? document.preview
      : await compute(document.prepare, previous, debugLabel: 'Map timetable');
  if (!context.mounted) return;
  ScheduleDocument.install(app.library, choice.name, previous, result);
  app.changed();
  await app.saved;
  if (context.mounted) {
    context.toast(
      app.saveError ??
          context.fmt(
            previous == null ? '成功导入课表「%s」\n共%d门课程' : '已覆盖课表「%s」\n共%d门课程',
            [result.name, result.courseCount],
          ),
    );
  }
}

Future<void> importByCode(
  BuildContext context, {
  required bool star,
  Network? transport,
}) async {
  final result = await showCardOverlay<ScheduleDocument>(
    context,
    (_) => _CodeDialog(star: star, transport: transport),
  );
  if (result != null && context.mounted) {
    await confirmScheduleImport(
      context,
      result,
      source: star ? '星链课表分享码导入' : null,
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.star, this.transport});
  final bool star;
  final Network? transport;
  @override
  State<_CodeDialog> createState() => _CodeState();
}

class _CodeState extends State<_CodeDialog> {
  final scope = NetworkScope();
  final field = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    scope.close();
    field.dispose();
    super.dispose();
  }

  Future<void> fetch() async {
    if (busy) return;
    final input = field.text.trim();
    if (input.isEmpty) {
      setState(() => error = widget.star ? '请输入有效的分享码' : '请输入口令');
      return;
    }
    final net = widget.transport ?? Network(scope: scope);
    final base = importDefaults(context.read.schedule);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final raw = widget.star
          ? await ThirdParty.fetchStarLink(input, client: net)
          : await ShareCodes(net).fetch(input);
      if (!mounted) return;
      final s = await compute(_fromCode, (
        raw,
        base,
        widget.star,
        Messages({
          for (final key in ['未命名课程', '未知教师', '未排地点', '分享的课表'])
            key: context.tr(key),
        }),
      ), debugLabel: 'Read shared timetable');
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, s);
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is NetworkStatus && e.code == 404
              ? '口令不存在或已过期'
              : messageFor(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.star ? '分享码' : '分享口令';
    return DialogPanel(
      title: context.tr(widget.star ? '星链课表分享码导入' : '口令导入'),
      summary: widget.star
          ? context.fmt('输入%s即可导入课表', [context.tr(label)])
          : context.tr('输入好友分享的口令，过期后需重新获取'),
      children: [
        gap,
        NexioTextField(
          label: context.tr(label),
          inDialog: true,
          autofocus: true,
          controller: field,
          readOnly: busy,
          maxLength: 512,
          // A single-line field would silently concatenate a pasted caption
          // and its code, sending unrelated text to the share service.
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          enableSuggestions: false,
          textInputAction: TextInputAction.newline,
          errorText: error == null ? null : context.tr(error!),
        ),
        SheetActions(busy ? null : fetch, ok: busy ? '正在导入…' : '获取课表', top: 16),
      ],
    );
  }
}
