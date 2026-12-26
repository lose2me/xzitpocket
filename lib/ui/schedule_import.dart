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

Future<void> openScheduleDocument(BuildContext context, String text) async {
  final document = await compute(_parse, (
    text,
    importDefaults(context.read.schedule),
  ), debugLabel: 'Parse timetable');
  if (context.mounted) await confirmScheduleImport(context, document);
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
            TextFormField(
              initialValue: initial,
              autofocus: true,
              maxLength: 80,
              textInputAction: TextInputAction.done,
              onChanged: (value) => update(() => name = value.trim()),
              decoration: dialogFieldDecoration(c, '课表名称'),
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
  );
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
        TextField(
          autofocus: true,
          controller: field,
          readOnly: busy,
          maxLength: 512,
          // A single-line field would silently concatenate a pasted caption
          // and its code, sending unrelated text to the share service.
          minLines: 1,
          maxLines: 3,
          keyboardType: TextInputType.text,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          decoration: dialogFieldDecoration(context, label).copyWith(
            errorText: error == null ? null : context.tr(error!),
            errorMaxLines: 3,
          ),
        ),
        SheetActions(busy ? null : fetch, ok: busy ? '正在导入…' : '获取课表', top: 16),
      ],
    );
  }
}
