import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'ai/import.dart';
import '../data/calendar_export.dart';
import 'schedule_import.dart';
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
    this.tools = false,
  });
  final bool embedded, exportFirst, tools;
  @override
  State<TransferPage> createState() => _TransferState();
}

class _TransferState extends State<TransferPage> with Operation {
  late int tab = widget.exportFirst ? 1 : 0;
  late int? toolsPage = widget.tools ? tab : null;

  @override
  void didUpdateWidget(TransferPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exportFirst != widget.exportFirst ||
        oldWidget.tools != widget.tools) {
      tab = widget.exportFirst ? 1 : 0;
      toolsPage = widget.tools ? tab : null;
    }
  }

  Schedule? export;
  int? alarm;
  void file({bool wakeUp = false}) => perform(() async {
    final raw = await context.read.device.pickText();
    if (raw == null || !mounted) return;
    final document = await readScheduleDocument(
      context,
      raw,
      wakeUpOnly: wakeUp,
    );
    if (mounted) await confirmScheduleImport(context, document);
  });

  void paste() => perform(() async {
    final s = await context.push<Schedule>(const PastePage());
    if (s != null && mounted) await reviewImport(context, s);
  });
  void code({bool star = false}) =>
      perform(() => importByCode(context, star: star));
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
    Widget section(int index, String name) {
      final expanded = toolsPage == index;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: NexioSection(context.tr(name))),
          Semantics(
            expanded: expanded,
            child: PageAction(
              expanded ? NexioSymbol.close : NexioSymbol.more,
              '其他操作',
              () => setState(() => toolsPage = expanded ? null : index),
              size: 20,
              color: context.actionColor,
            ),
          ),
        ],
      );
    }

    return PageShell(
      '导入导出',
      embedded: widget.embedded,
      contentTop: 0,
      tabs: PageTabs(
        const ['导入', '导出'],
        tab,
        (v) => setState(() => tab = v),
        (page) => [
          if (page == 0) ...[
            section(page, '导入方式'),
            NexioCardExpand(
              visible: toolsPage == page,
              builder: (_) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NexioCard(
                    children: [tile('粘贴课表数据', '支持 JSON、ICS 和纯文本', paste)],
                  ),
                  const Note('文件在本机解析。口令仅发送至对应的 Nexio 或星链服务。'),
                  gap,
                ],
              ),
            ),
            NexioCard(
              children: [
                tile(
                  'AI 文本导入',
                  '粘贴由AI解析后的课程进行导入',
                  () => context.push(const AiImportPage()),
                ),
              ],
            ),
            gap,
            NexioCard(
              children: [
                tile(
                  'CalDAV 导入',
                  '连接 CalDAV 服务器导入或定时同步',
                  () => context.push(const CalDavPage()),
                ),
              ],
            ),
            NexioSection(context.tr('文件与口令')),
            NexioCard(
              children: [
                tile('分享口令导入', '输入好友分享的口令导入课表', () => code()),
                tile(
                  'WakeUp 课表文件导入',
                  '选择 WakeUp 导出的课表文件',
                  () => file(wakeUp: true),
                ),
                tile('星链课表分享码导入', '输入星链课表分享码即可获取', () => code(star: true)),
              ],
            ),
            gap,
            NexioCard(
              children: [
                tile('JSON 文件导入', '支持拾光课程表/Nexio课程表', file),
                tile('ICS 文件导入', '从日程文件导入课程', file),
              ],
            ),
          ] else ...[
            section(page, '导出课表'),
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
            NexioCardExpand(
              visible: toolsPage == page,
              builder: (_) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  gap,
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
                      const AgendaCalendarTile(),
                      tile(
                        '导出文本',
                        '仅包含节次时间和课程基本信息',
                        () => output(s, FileFormat.text),
                      ),
                    ],
                  ),
                  const Note('导出的文件可能包含教师、教室和课程备注，请在分享前检查内容。'),
                ],
              ),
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
                    () => showWatchSheet(context, s),
                  ),
                ],
              ],
            ),
          ],
        ],
        busy: busy,
      ),
    );
  }
}

class PastePage extends StatefulWidget {
  const PastePage({super.key});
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
    '粘贴课表数据',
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
                importDefaults(context.read.schedule),
              ));
              if (context.mounted) Navigator.pop(context, parsed);
            }),
    ),
    children: [
      NexioCard(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(
            controller: field,
            keyboardType: TextInputType.multiline,
            minLines: 6,
            maxLines: 14,
            decoration: InputDecoration(
              hintText: context.tr('粘贴课表数据'),
              border: InputBorder.none,
            ),
          ),
        ],
      ),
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
