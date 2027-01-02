import '../data/holidays.dart';
import '../domain/schedule.dart';
import '../domain/reschedule.dart';
import 'kit.dart';
import 'operation.dart';
import '../domain/teaching_weeks.dart';
import 'holiday_editor.dart';
import 'week_reorganization.dart';
import 'empty_state.dart';
import 'entry_time.dart' show SectionPicker;

class HolidaysPage extends StatefulWidget {
  const HolidaysPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<HolidaysPage> createState() => _HolidaysState();
}

class _HolidaysState extends State<HolidaysPage> with Operation {
  int tab = 0;
  late int year = context.read.today.year.clamp(
    context.read.schedule.start.year,
    context.read.schedule.lastYear,
  );

  Future<void> moveDay() async {
    final m = context.read;
    final s = m.schedule;
    final from = await pickDate(context, m.today, help: context.tr('选择原上课日期'));
    if (from == null || !mounted) return;
    final to = await pickDate(
      context,
      from.addDays(1),
      help: context.tr('选择调至日期'),
    );
    if (to == null || !mounted || s != m.schedule) return;
    final move = s.planDayMove(from, to, agenda: m.library.agenda);
    final description = [
      '${from.iso} → ${to.iso}',
      for (final e in move.arrivals) '${context.timeSpan(e.span)} ${e.title}',
      if (move.conflicts.isNotEmpty)
        context.fmt('与 %s 重叠，原有安排将保留。', [move.conflicts.join('、')]),
      context.tr('仅移动当天的课程。其他周、日程和特殊时段不变。'),
    ].join('\n');
    if (!await confirm(context, '整日调课', description, ok: '移动') || !mounted) {
      return;
    }
    if (s != m.schedule || !move.apply()) {
      throw const FormatException('课程已变化，请重新选择');
    }
    m.changed();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.fmt('已移动 %d 门课程', [move.arrivals.length])),
        action: SnackBarAction(
          label: context.tr('撤销'),
          onPressed: () {
            if (m.library.schedules.contains(s) && move.undo()) {
              m.changed();
            } else if (mounted) {
              context.toast('课表已修改，无法撤销');
            }
          },
        ),
      ),
    );
  }

  Future<void> importYear() async {
    final m = context.read;
    final s = m.schedule;
    final selected = year;
    final items = await const HolidayCalendar().load(
      selected,
      alternate: s.options.flag('holidayAlt'),
    );
    if (!mounted || s != m.schedule) return;
    if (!await confirm(
      context,
      context.fmt('导入 %s 年法定节假日', [selected]),
      context.fmt('找到 %s 段假期和 %s 个调休工作日。将替换本年度之前导入的安排，并保留手动修改的内容。', [
        items.where((e) => !e.workday).length,
        items.where((e) => e.workday).length,
      ]),
      ok: '导入',
    )) {
      return;
    }
    s.holidays = HolidayCalendar.merge(s.holidays, selected, items);
    m.changed();
  }

  Future<void> edit({Holiday? previous, bool work = false}) async {
    final model = context.read;
    final term = model.schedule;
    final today = model.today;
    final day = today.day.clamp(1, DateUtils.getDaysInMonth(year, today.month));
    final result = await sheet<HolidayChange>(
      context,
      HolidayEditor(
        term,
        DateTime(year, today.month, day),
        work: work,
        previous: previous,
      ),
      full: true,
    );
    if (result == null || !mounted) return;
    term.holidays.remove(previous);
    if (result.entry case final entry?) {
      term.holidays.add(entry);
      term.holidays.sort((a, b) => a.start.compareTo(b.start));
      year = entry.start.year;
    }
    model.changed();
  }

  List<Widget> annual(AppModel model) {
    final term = model.schedule;
    final entries =
        term.holidays
            .where((e) => e.start.year <= year && e.end.year >= year)
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final years = {
      for (int i = term.start.year; i <= term.lastYear; i++) i,
      year,
      for (final h in term.holidays) ...[h.start.year, h.end.year],
    }.toList()..sort();
    return [
      gap,
      NexioCard(
        children: [
          OptionTile<int>(
            '年份',
            year,
            {for (final y in years) y: '$y'},
            (v) => setState(() => year = v),
            literalOptions: true,
          ),
          if (term.holidays.isNotEmpty || !term.options.flag('holidays', true))
            ToggleTile('启用节假日与调休', term.options.flag('holidays', true), (v) {
              term.options['holidays'] = v;
              model.changed();
            }),
        ],
      ),
      const _Section('假期与调休', '假期日期不会发送课程提醒。调休日按补课安排调度课程。'),
      NexioCard(
        children: [
          if (entries.isEmpty)
            PageEmptyState(
              NexioSymbol.years,
              '暂无假期或调休安排',
              '导入后可修改假期和补班日期',
              action: NexioButton(
                busy ? context.tr('同步中…') : context.fmt('导入 %s 年法定节假日', [year]),
                flat: true,
                primary: false,
                fontWeight: FontWeight.normal,
                onPressed: busy ? null : () => perform(importYear),
              ),
            )
          else
            for (final h in entries)
              _Entry(h, () => edit(previous: h, work: h.workday)),
        ],
      ),
      gap,
      NexioCard(
        children: [
          NexioTile(context.tr('添加节假日'), onTap: () => edit()),
          NexioTile(context.tr('添加调休工作日'), onTap: () => edit(work: true)),
        ],
      ),
    ];
  }

  List<Widget> options(Schedule term) {
    return [
      const _Section('教学周重组', '长假可能使后续教学周顺延。可以把两个原始周的上半段和下半段合并为一个教学周。', top: 0),
      NexioCardExpand(
        visible: term.rules.isNotEmpty,
        builder: (c) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: NexioCard(
            children: [
              for (final (index, rule) in term.rules.indexed)
                NexioTile(
                  c.fmt('重组规则 %d', [index + 1]),
                  subtitle: weekRuleDescription(c, term, rule),
                  onTap: () => editTeachingWeek(c, rule),
                ),
            ],
          ),
        ),
      ),
      NexioCard(
        children: [
          NexioTile(
            context.tr('添加教学周重组规则'),
            onTap: () => editTeachingWeek(context),
          ),
        ],
      ),
      const _Section('节假日课程排除', '假期前一天停上所选节次，假期最后一天仅恢复所选节次。以上规则不会取消考试和日程。'),
      const _SectionRange('before', '假期前日课程排除'),
      gap,
      const _SectionRange('after', '假期末天课程排除'),
      NexioSection(context.tr('整日调课')),
      NexioCard(
        children: [
          NexioTile(
            context.tr('移动一天的课程'),
            subtitle: context.tr('可在确认前预览时间冲突'),
            onTap: busy ? null : () => perform(moveDay),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    return PageShell(
      '节假日与调休',
      embedded: widget.embedded,
      actions: [
        PageAction(
          NexioSymbol.update,
          '导入法定节假日',
          busy ? null : () => perform(importYear),
          size: 27,
        ),
      ],
      tabs: PageTabs(
        const ['年度安排', '其他操作'],
        tab,
        (v) => setState(() => tab = v),
        (page) => page == 0 ? annual(model) : options(model.schedule),
        busy: busy,
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.help, {this.top = 12});
  final String title, help;
  final double top;

  @override
  Widget build(BuildContext c) => Padding(
    padding: EdgeInsetsDirectional.only(top: top, start: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            c.tr(title),
            style: const TextStyle(
              color: nexioMuted,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        NexioMorphMenu(
          label: c.tr(title),
          description: c.tr(help),
          items: const [],
          surfaceBuilder: glassMenuSurface,
          anchorPadding: const EdgeInsetsDirectional.fromSTEB(8, 9, 9, 9),
          haptics: c.model.prefs.flag('haptic', true),
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: NexioIcon(NexioSymbol.info, size: 20, color: c.accent),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry(this.item, this.open);
  final Holiday item;
  final VoidCallback open;
  @override
  Widget build(BuildContext c) {
    final color = item.workday ? c.secondary : c.accent;
    final follow = item.follow;
    String display(DateTime date) => date.iso.replaceAll('-', '/');
    final detail = item.workday
        ? (follow == null
              ? c.tr('待配置补班课程')
              : c.fmt('上 %d月%d日 的课', [follow.month, follow.day]))
        : item.end == item.start
        ? ''
        : c.fmt('至 %s', [display(item.end)]);
    return NexioTile(
      item.name.isEmpty ? c.tr(item.workday ? '调休工作日' : '节假日') : item.name,
      subtitle: [display(item.start), if (detail.isNotEmpty) detail].join(' '),
      onTap: open,
      chevron: true,
      trailing: Container(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          c.tr(item.workday ? '班' : '假'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _SectionRange extends StatelessWidget {
  const _SectionRange(this.field, this.title);
  final String field, title;

  Future<void> pick(BuildContext context) async {
    final m = context.read;
    final term = m.schedule;
    final rule = object(term.options[field]);
    if (term.routine.count == 0) {
      context.toast('当前课表尚未配置节次');
      return;
    }
    final result = await sheet<(int, int)>(
      context,
      SectionPicker(
        rule.integer('startSection', 1),
        rule.integer('endSection', 1),
        term.routine.count,
      ),
    );
    if (result == null || !context.mounted) return;
    term.options[field] = {
      ...rule,
      'startSection': result.$1,
      'endSection': result.$2,
    };
    m.changed();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final options = m.schedule.options;
    final rule = object(options[field]);
    return NexioCard(
      children: [
        ToggleTile(title, rule.flag('enabled'), (v) {
          options[field] = {...rule, 'enabled': v};
          m.changed();
        }),
        NexioTile(
          context.tr('节次范围'),
          subtitle: context.fmt('第%d-%d节', [
            rule.integer('startSection', 1),
            rule.integer('endSection', 1),
          ]),
          onTap: () => pick(context),
        ),
      ],
    );
  }
}

class HolidaySourceTile extends StatelessWidget {
  const HolidaySourceTile({super.key});
  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final options = model.schedule.options;
    return OptionTile<bool>(
      '节假日数据源',
      options.flag('holidayAlt'),
      const {false: '国务院', true: 'APIHubs'},
      (alt) {
        options['holidayAlt'] = alt;
        model.changed(sync: false);
      },
      subtitle: '假期与调休安排的获取来源',
    );
  }
}
