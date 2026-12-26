import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import '../data/plain.dart';
import '../data/calendar_export.dart';
import '../data/share.dart';
import '../data/transfer.dart';
import '../domain/schedule.dart';
import 'kit.dart';
import 'agenda_calendar_tile.dart';
import 'operation.dart';
import 'watch.dart';
import 'caldav.dart';
import 'import_courses.dart';
import '../domain/course.dart';
import '../platform/device.dart';
import 'share_card.dart';

Schedule _parse((String, Schedule) input) =>
    Transfer.decode(input.$1, input.$2);

class TransferPage extends StatefulWidget {
  const TransferPage({
    super.key,
    this.embedded = false,
    this.exportFirst = false,
  });
  final bool embedded, exportFirst;
  @override
  State<TransferPage> createState() => _TransferState();
}

class _TransferState extends State<TransferPage> with Operation {
  late int tab = widget.exportFirst ? 1 : 0;

  @override
  void didUpdateWidget(TransferPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exportFirst != widget.exportFirst) {
      tab = widget.exportFirst ? 1 : 0;
    }
  }

  Schedule? export;
  int? alarm;
  void file() => perform(() async {
    final raw = await context.read.device.pickText();
    if (raw != null && mounted) await parse(raw);
  });
  Future<void> parse(String raw) async {
    final s = context.read.schedule;
    final parsed = raw.length > 4096 || raw.contains('TZID=')
        ? await compute(_parse, (raw, s))
        : Transfer.decode(raw, s);
    if (mounted) await reviewImport(context, parsed);
  }

  void paste({bool ai = false}) => perform(() async {
    final s = await context.push<Schedule>(PastePage(ai: ai));
    if (s != null && mounted) await reviewImport(context, s);
  });
  void code({bool star = false}) => perform(() async {
    final m = context.read;
    final value = await editText(
      context,
      star ? '星链课表分享码导入' : '分享口令导入',
      limit: 512,
      lines: 3,
      hint: star ? '输入星链分享码' : '输入好友分享的口令',
    );
    if (value == null || !mounted) return;
    final s = star
        ? await Transfer.starLink(value, m.schedule)
        : await const ShareCodes().read(value, m.schedule);
    if (mounted) await reviewImport(context, s);
  });
  void syncCalendar(Schedule schedule) => perform(() async {
    final device = context.read.device;
    final chosen = alarm;
    final raw = await compute(CalendarEvent.native, (schedule, chosen));
    if (!mounted) return;
    final remind = chosen == null
        ? context.tr('不设置日历提醒')
        : chosen == 0
        ? context.tr('准时提醒')
        : context.fmt('提前 %d 分钟提醒', [chosen]);
    final accepted = await confirm(
      context,
      '同步到日历',
      context.fmt(
        '将「%s」的课程、时间、地点和教师写入系统日历，%s。同步会替换本应用上次写入的课程，个人日程不受影响。系统可能按你的账号设置同步日历。',
        [schedule.name, remind],
      ),
      ok: '同步',
    );
    if (!mounted || !accepted) return;
    final granted = await device.calendarPermission();
    if (!granted) throw const FormatException('请先在系统设置中允许日历访问');
    if (!mounted) return;
    final count = await device.syncCalendar(raw);
    if (mounted) context.toast(context.fmt('已同步 %s 条课程到系统日历', [count]));
  });

  void output(Schedule s, FileFormat format, {bool clipboard = false}) =>
      perform(() async {
        final text = format.encode(s, alarm: alarm);
        if (clipboard) {
          await Clipboard.setData(ClipboardData(text: text));
          if (mounted) context.toast('已复制到剪贴板');
          return;
        }
        final saved = await context.read.device.exportText(
          '${s.name}.${format.extension}',
          text,
        );
        if (mounted && saved) context.toast('导出成功');
      });

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final s = m.library.schedules.contains(export) ? export! : m.schedule;
    Widget tile(String title, String description, VoidCallback callback) =>
        NexioTile(
          context.tr(title),
          subtitle: context.tr(description),
          onTap: callback,
          enabled: !busy,
        );
    return PageShell(
      '导入导出',
      embedded: widget.embedded,
      tabs: PageTabs(
        const ['导入', '导出'],
        tab,
        (v) => setState(() => tab = v),
        (page) => [
          if (page == 0) ...[
            NexioSection(context.tr('导入方式')),
            NexioCard(
              children: [
                tile('AI 文本导入', '粘贴由AI解析后的课程进行导入', () => paste(ai: true)),
              ],
            ),
            NexioSection(context.tr('文件与口令')),
            NexioCard(
              children: [
                tile('分享口令导入', '输入好友分享的口令导入课表', () => code()),
                tile('星链课表分享码导入', '输入星链课表分享码即可获取', () => code(star: true)),
              ],
            ),
            gap,
            NexioCard(
              children: [
                tile('JSON 文件导入', '支持拾光课程表/Nexio课程表', file),
                tile('ICS 文件导入', '从日历文件导入课程', file),
                tile(
                  'CalDAV 导入',
                  '按日期范围读取远程日历',
                  () => perform(() async {
                    final result = await context.push<Schedule>(
                      const CalDavPage(),
                    );
                    if (context.mounted && result != null) {
                      await reviewImport(context, result);
                    }
                  }),
                ),
                tile('WakeUp 课表文件导入', '选择本地导出的课表文件', file),
                tile('粘贴课表数据', '支持 JSON、ICS 和纯文本', () => paste()),
              ],
            ),
            const Note('文件在本机解析。口令仅发送至对应的 Nexio 或星链服务。'),
          ] else ...[
            NexioSection(context.tr('导出课表')),
            NexioCard(
              children: [
                OptionTile<Schedule>(
                  '选择课表',
                  s,
                  {for (final item in m.library.schedules) item: item.name},
                  (next) => setState(() => export = next),
                  literalOptions: true,
                ),
              ],
            ),
            NexioSection(context.tr('导出格式')),
            NexioCard(
              children: [
                tile(
                  'JSON 格式导出',
                  '导出课表为JSON格式',
                  () => output(s, FileFormat.json),
                ),
                tile(
                  'ICS 格式导出',
                  '导出课表为日程格式',
                  () => output(s, FileFormat.calendar),
                ),
                tile(
                  '口令分享导出',
                  '生成趣味口令与分享图片',
                  () => perform(() => shareSchedule(context, s)),
                ),
              ],
            ),
            gap,
            NexioCard(
              children: [
                tile('同步到日历', '把课表逐节课写进系统日历', () => syncCalendar(s)),
                if (Device.android) ...[
                  tile(
                    '导出到手环',
                    '打包JSON并推送到手表/手环',
                    () => context.push(WatchPage(s, band: true)),
                  ),
                  tile(
                    '导出到安卓手表',
                    '通过蓝牙把课表发送到安卓手表',
                    () => context.push(WatchPage(s)),
                  ),
                ],
                const AgendaCalendarTile(),
              ],
            ),
            NexioSection(context.tr('其他操作')),
            NexioCard(
              children: [
                tile(
                  '复制课表数据',
                  '复制为 JSON 格式',
                  () => output(s, FileFormat.json, clipboard: true),
                ),
                OptionTile<int>('日历提醒', alarm ?? -1, {
                  -1: '不提醒',
                  0: '准时',
                  for (final v in [5, 10, 15, 20, 30, 60])
                    v: context.fmt('提前 %d 分钟', [v]),
                }, (v) => setState(() => alarm = v < 0 ? null : v)),
                tile(
                  '导出文本',
                  '仅包含节次时间和课程基本信息',
                  () => output(s, FileFormat.text),
                ),
              ],
            ),
            const Note('导出的文件可能包含教师、教室和课程备注，请在分享前检查内容。'),
          ],
        ],
        busy: busy,
      ),
    );
  }
}

class PastePage extends StatefulWidget {
  const PastePage({super.key, required this.ai});
  final bool ai;
  @override
  State<PastePage> createState() => _PasteState();
}

class _PasteState extends State<PastePage> with Operation {
  final field = TextEditingController();
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageShell(
    widget.ai ? 'AI 文本导入' : '粘贴课表数据',
    bottom: NexioButton(
      context.tr('解析课表'),
      onPressed: busy
          ? null
          : () => perform(() async {
              if (field.text.trim().isEmpty) {
                throw const FormatException('请先输入课表');
              }
              final parsed = await compute(_parse, (
                field.text,
                context.read.schedule,
              ));
              if (context.mounted) Navigator.pop(context, parsed);
            }),
    ),
    children: [
      if (widget.ai) ...[
        NexioCard(
          children: [
            NexioTile(
              context.tr('复制提示词'),
              subtitle: context.tr('将提示词和课表交给你选择的 AI，再将结果粘贴到下方'),
              trailing: const NexioIcon(NexioSymbol.copy),
              onTap: () async {
                await Clipboard.setData(
                  const ClipboardData(text: PlainSchedule.prompt),
                );
                if (context.mounted) context.toast('提示词已复制');
              },
            ),
          ],
        ),
        const Note('课程名称 | 教室 | 教师 | 星期 | 开始节次 | 结束节次 | 周次'),
      ],
      NexioCard(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(
            controller: field,
            keyboardType: TextInputType.multiline,
            minLines: 6,
            maxLines: 14,
            decoration: InputDecoration(
              hintText: widget.ai
                  ? context.tr('高等数学|A101|王老师|1|1|2|1-16')
                  : context.tr('粘贴课表数据'),
              border: InputBorder.none,
            ),
          ),
        ],
      ),
      if (widget.ai) const Note('课程表只在本机解析，请先从原始材料里移除不需要分享的个人信息。'),
    ],
  );
}

Future<void> reviewImport(BuildContext context, Schedule s) async {
  final m = context.read;
  final current = m.schedule;
  var mode = ImportMode.create;
  final all = s.allCourses.toList();
  var included = all;
  final accepted = await sheet<bool>(
    context,
    StatefulBuilder(
      builder: (c, update) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetTitle('确认导入'),
          NexioTile(
            s.name,
            subtitle: c.fmt('%s 门课程 %s 周 每天 %s 节', [
              included.length,
              s.weeks,
              s.routine.count,
            ]),
            onTap: () async {
              final name = await editText(c, '课表名称', value: s.name);
              if (c.mounted && name != null) update(() => s.name = name);
            },
          ),
          NexioTile(
            c.tr('开始上课日期'),
            detail: s.start.iso,
            onTap: () async {
              final d = await pickDate(c, s.start, help: '开始上课日期');
              if (d != null && c.mounted) update(() => s.start = d);
            },
          ),
          gap,
          Segments(
            const ['新建课表', '追加课程', '覆盖课表'],
            mode.index,
            (v) => update(() => mode = ImportMode.values[v]),
          ),
          Note(switch (mode) {
            ImportMode.create => c.fmt('新建「%s」，保留原有课表。', [
              m.library.available(s.name),
            ]),
            ImportMode.append => c.fmt('按「%s」的周次和作息追加，原有课程保持不变。', [
              current.name,
            ]),
            ImportMode.replace => c.fmt('将替换「%s」的全部课程、作息与学期设置。', [
              current.name,
            ]),
          }),
          for (final course in included.take(4))
            NexioTile(
              course.name,
              subtitle: c.courseTimes(course),
              chevron: false,
            ),
          NexioTile(
            c.tr('选择导入课程'),
            detail: '${included.length} / ${all.length}',
            onTap: () async {
              final picked = await c.push<List<CourseRecord>>(
                ImportCourses(all, selected: included),
              );
              if (picked != null && c.mounted) update(() => included = picked);
            },
          ),
          SheetActions(
            () => Navigator.pop(c, true),
            ok: '导入',
            okColor: mode == ImportMode.replace ? Colors.red : null,
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || accepted != true || current != m.schedule) return;
  if (mode == ImportMode.replace &&
      !await confirm(
        context,
        '覆盖课表',
        '当前课表将被替换，确认继续吗？',
        ok: '覆盖',
        destructive: true,
      )) {
    return;
  }
  if (!context.mounted || current != m.schedule) return;
  s.addAll(included, replace: true);
  Transfer.apply(m.library, s, mode);
  m.changed();
  await m.saved;
  if (context.mounted) {
    context.toast(m.saveError ?? context.fmt('已导入 %s 门课程', [s.courseCount]));
  }
}
