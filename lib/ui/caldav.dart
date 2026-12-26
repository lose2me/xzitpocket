import '../data/caldav.dart';
import '../data/caldav_import.dart';
import '../data/caldav_settings.dart';
import '../domain/schedule.dart';
import 'kit.dart';

part 'caldav_details.dart';

class CalDavPage extends StatefulWidget {
  const CalDavPage({super.key, this.sync});
  final CalDavSync? sync;
  @override
  State<CalDavPage> createState() => _CalDavState();
}

enum _Task { restore, discover, save, read }

class _CalDavState extends State<CalDavPage> {
  final url = TextEditingController(),
      user = TextEditingController(),
      password = TextEditingController();
  late final CalDavSync sync = widget.sync ?? context.read.calDav;
  List<CalDavCalendar> calendars = const [];
  CalDavCalendar? selected;
  String? issue, connectionIssue;
  _Task? task;
  bool get busy => task != null;

  @override
  void initState() {
    super.initState();
    sync.editing(true);
    if (sync.history.key.isNotEmpty) restore();
  }

  @override
  void dispose() {
    sync.editing(false);
    for (final field in [url, user, password]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> restore() async {
    task = _Task.restore;
    try {
      final source = await sync.restore();
      if (!mounted || source == null) return;
      url.text = source.server;
      user.text = source.user;
      password.text = source.password;
      selected = source.calendar;
    } on Exception {
      issue = '无法读取已保存的连接，请重新测试';
    } finally {
      if (mounted) setState(() => task = null);
    }
  }

  void edit({bool server = false}) {
    if (server) password.clear();
    if (selected == null && connectionIssue == null && issue == null) return;
    if (selected != null && sync.history.hours > 0) sync.setInterval(0);
    setState(() {
      selected = null;
      calendars = const [];
      issue = connectionIssue = null;
    });
  }

  Future<void> run(_Task action, Future<void> Function() work) async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      task = action;
      issue = connectionIssue = null;
    });
    try {
      await work();
    } on Exception catch (e) {
      if (!mounted) return;
      final error = calDavProblem(e);
      if (action == _Task.discover) {
        calendars = const [];
        connectionIssue = error;
      } else {
        issue = error;
        if (action == _Task.read) sync.failed(error);
      }
    } finally {
      if (mounted) setState(() => task = null);
    }
  }

  Future<void> bind(CalDavCalendar calendar) async {
    final source = CalDavSource(
      url.text.trim(),
      user.text.trim(),
      password.text,
      calendar,
    );
    await sync.bind(source, sync.target ?? context.read.schedule);
    selected = calendar;
  }

  void discover() => run(_Task.discover, () async {
    final found = await sync.discover(url.text, user.text, password.text);
    if (!mounted) return;
    final current = found.where((c) => c.url == selected?.url).firstOrNull;
    if (current == null || sync.target == null) {
      await bind(current ?? found.first);
    }
    calendars = found;
    selected = current ?? found.first;
  });

  void clear() async {
    if (!await confirm(
          context,
          '清除连接',
          '移除本机保存的日历账号和密码，并关闭定时导入。已导入的课程将保留。',
          ok: '清除',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    await run(_Task.save, () async {
      await sync.clear();
      if (!mounted) return;
      url.clear();
      user.clear();
      password.clear();
      selected = null;
      calendars = const [];
    });
  }

  void importCalendar() => run(_Task.read, () async {
    final plan = await sync.preview();
    if (!mounted) return;
    final accepted = await confirm(
      context,
      '确认导入',
      _planText(context, plan),
      ok: '导入',
    );
    if (!mounted) return;
    if (!accepted) {
      sync.cancel();
      return;
    }
    await sync.apply(plan);
    if (mounted) {
      context.toast(
        context.fmt('已导入 %d 门课程（新增 %d 更新 %d 移除 %d）', [
          plan.count,
          plan.added,
          plan.updated,
          plan.removed,
        ]),
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final app = context.model;
    final history = sync.history;
    final term = history.targetId.isEmpty ? app.schedule : sync.target;
    final connected = calendars.isNotEmpty;
    final active = !busy && selected != null && sync.target != null;
    final error = Theme.of(context).colorScheme.error;
    final hint = TextStyle(fontSize: 14, color: context.summaryColor);
    final auto = history.hours > 0;
    return PageShell(
      'CalDAV 导入',
      actions: [
        PageAction(
          connected ? NexioSymbol.ok : NexioSymbol.play,
          connected ? '已连接' : '测试连接',
          busy ? null : discover,
          color: connected ? const Color(0xff4caf50) : null,
        ),
      ],
      floatingBottom: true,
      contentBottom: 72,
      bottom: NexioButton(
        context.tr(task == _Task.read ? '正在导入…' : '开始导入'),
        color: active ? null : Color.lerp(context.accent, context.bg, .14),
        foregroundColor: Theme.of(
          context,
        ).colorScheme.onPrimary.withValues(alpha: active ? 1 : .45),
        onPressed: active ? importCalendar : null,
      ),
      children: [
        NexioSection(context.tr('服务器配置'), top: 7),
        AbsorbPointer(
          absorbing: busy,
          child: NexioCard(
            children: [
              EntryField(
                '服务器地址',
                url,
                hint: 'https://...',
                keyboard: TextInputType.url,
                maxLength: 1024,
                onChanged: (_) => edit(server: true),
              ),
              EntryField(
                '账号',
                user,
                hint: '必填',
                maxLength: 256,
                onChanged: (_) => edit(),
              ),
              EntryField(
                '密码',
                password,
                hint: '必填',
                obscure: true,
                maxLength: 512,
                onChanged: (_) => edit(),
                onSubmitted: (_) => discover(),
              ),
            ],
          ),
        ),
        NexioSection(context.tr('选择日历'), top: 18),
        NexioCard(
          children: [
            if (connected && selected != null)
              OptionTile<CalDavCalendar>(
                '同步日历',
                selected!,
                {for (final c in calendars) c: c.name},
                busy
                    ? null
                    : (c) {
                        if (c != selected) run(_Task.save, () => bind(c));
                      },
                literalOptions: true,
                maxHeight: 8 * 48,
              )
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  connectionIssue != null
                      ? context.fmt('连接失败：%s', [context.tr(connectionIssue!)])
                      : task == _Task.discover
                      ? context.tr('正在连接…')
                      : selected?.name ?? context.tr('先测试连接，再选择要导入的日历'),
                  style: hint.copyWith(
                    color: connectionIssue == null
                        ? context.summaryColor
                        : error,
                  ),
                ),
              ),
          ],
        ),
        NexioSection(context.tr('导入设置'), top: 20),
        NexioCard(
          children: [
            OptionTile<int>(
              '目标课表',
              term == null ? -1 : app.library.schedules.indexOf(term),
              {for (final (i, s) in app.library.schedules.indexed) i: s.name},
              busy
                  ? null
                  : (index) => sync.setTarget(app.library.schedules[index]),
              subtitle: term == null ? '请选择目标课表' : null,
              literalOptions: true,
              maxHeight: 8 * 48,
            ),
            if (term != null && term.courseCount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Text(
                  _semester(context, term),
                  style: hint.copyWith(fontSize: 13),
                ),
              ),
            if (issue != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Text(
                  context.tr(issue!),
                  style: hint.copyWith(color: error),
                ),
              ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            ToggleTile(
              '定时导入',
              auto,
              (on) => sync.setInterval(on ? 24 : 0),
              enabled: !busy,
            ),
            NexioCardExpand(
              visible: auto,
              builder: (_) => OptionTile<int>(
                '导入频率',
                history.hours,
                _intervals,
                busy ? null : sync.setInterval,
              ),
            ),
          ],
        ),
        gap,
        _History(history),
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            history.key.isNotEmpty ? 12 : 0,
          ),
          child: Text(
            context.tr(_location),
            style: hint.copyWith(fontSize: 13, height: 1.42),
          ),
        ),
        if (history.key.isNotEmpty)
          NexioCard(
            children: [
              NexioTile(context.tr('清除连接'), enabled: !busy, onTap: clear),
            ],
          ),
      ],
    );
  }
}
