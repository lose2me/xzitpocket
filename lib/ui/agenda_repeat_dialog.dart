import 'package:flutter/foundation.dart' show listEquals;
import 'dart:math' as math;
import '../domain/agenda.dart';
import 'agenda_repeat_labels.dart';
import 'kit.dart';

class AgendaRepeatDialog extends StatefulWidget {
  const AgendaRepeatDialog(this.pattern, {super.key});
  final AgendaPattern pattern;
  @override
  State<AgendaRepeatDialog> createState() => _RuleState();
}

class _RuleState extends State<AgendaRepeatDialog> {
  static const _units = {1: '天', 2: '周', 3: '月', 5: '年'};
  static const _limits = {1: 99, 2: 52, 3: 12, 5: 10};
  static const _weekdayGroups = [
    [1],
    [2],
    [3],
    [4],
    [5],
    [6],
    [7],
    [1, 2, 3, 4, 5],
    [6, 7],
    [1, 2, 3, 4, 5, 6, 7],
  ];

  AgendaPattern get rule => widget.pattern;
  DateTime get date => rule.anchor;
  late int frequency = switch (rule.unit) {
    0 => 1,
    4 => 3,
    _ => rule.unit,
  };
  late final intervals = {frequency: rule.interval};
  late Set<int> weekdays = rule.days.toSet();
  late Set<int> months = rule.months.toSet();
  late Set<int> dates = rule.monthDays.toSet();
  late int day = dates.first.clamp(
    1,
    DateUtils.getDaysInMonth(date.year, date.month),
  );
  late int mode = rule.unit == 4
      ? 1
      : dates.length > 1 || !dates.contains(day)
      ? 2
      : 0;
  late int order = repeatOrdinals.keys.toList().indexOf(rule.ordinal);
  late int weekday = _weekdayGroups.indexWhere(
    (group) => listEquals(group, rule.days),
  );
  late Set<int> customDays = rule.days.toSet();

  @override
  void initState() {
    super.initState();
    if (weekday == -1) weekday = _weekdayGroups.length;
  }

  void accept() {
    final unit = frequency == 3 && mode == 1 ? 4 : frequency;
    final selected = weekday == _weekdayGroups.length
        ? (customDays.toList()..sort())
        : _weekdayGroups[weekday];
    Navigator.pop(context, <String, dynamic>{
      'unit': unit,
      'interval': intervals[frequency] ?? 1,
      if (unit == 2) 'days': weekdays.toList()..sort(),
      if (unit == 3) 'monthDays': mode == 0 ? [day] : (dates.toList()..sort()),
      if (unit == 4) ...{
        'ordinal': repeatOrdinals.keys.elementAt(order),
        'days': selected,
      },
      if (unit == 5) ...{
        'months': months.toList()..sort(),
        if (rule.unit == 5 &&
            (rule.monthDays.length != 1 || rule.monthDays.first != date.day))
          'monthDays': rule.monthDays,
      },
    });
  }

  Widget grid(
    String key,
    int count,
    int columns,
    Set<int> values,
    String Function(int) label,
    ValueChanged<Set<int>> update,
  ) => NexioRangeGrid(
    key: ValueKey('agenda-$key'),
    count: count,
    columns: columns,
    selection: values,
    label: label,
    haptics: context.model.prefs.flag('haptic', true),
    onChanged: (next) {
      if (next.isNotEmpty) setState(() => update(next));
    },
  );

  Widget weekGrid(Set<int> values, ValueChanged<Set<int>> update) => grid(
    'days',
    7,
    7,
    values,
    (i) => context.weekday(i, short: true),
    update,
  );

  List<Widget> monthly() => [
    NexioCard(
      color: context.chip,
      children: [
        OptionTile(
          '按月',
          mode,
          const {0: '日期', 1: '星期', 2: '多选日期'},
          (v) => setState(() {
            if (mode == 0 && v == 2) dates = {day};
            mode = v;
          }),
        ),
      ],
    ),
    gap,
    if (mode == 0)
      NexioMonthCalendar(
        first: DateTime(date.year, date.month, day),
        showHeader: false,
        padding: EdgeInsets.zero,
        weekdayLabel: (i) => context.weekday(i, short: true),
        onChanged: (d, _) => setState(() => day = d.day),
      )
    else if (mode == 1) ...[
      Row(
        children: [
          Expanded(
            child: _LoopWheel(
              label: context.tr('每月第几个'),
              initial: order,
              max: repeatOrdinals.length - 1,
              format: (v) => context.tr(repeatOrdinals.values.elementAt(v)),
              onChanged: (v) => order = v,
            ),
          ),
          smallGap,
          Expanded(
            child: _LoopWheel(
              label: context.tr('星期'),
              initial: weekday,
              max: _weekdayGroups.length,
              format: (v) => v == _weekdayGroups.length
                  ? context.tr('自定义')
                  : context.repeatWeekdays(_weekdayGroups[v]),
              onChanged: (v) => setState(() => weekday = v),
            ),
          ),
        ],
      ),
      if (weekday == _weekdayGroups.length)
        weekGrid(customDays, (next) => customDays = next),
    ] else ...[
      grid('monthDays', 31, 7, dates, (v) => '$v', (next) => dates = next),
      ToggleTile(
        '每月最后一天',
        dates.contains(-1),
        (v) => setState(() {
          if (v) {
            dates.add(-1);
          } else {
            dates.remove(-1);
            if (dates.isEmpty) dates.add(day);
          }
        }),
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final interval = intervals[frequency] ?? 1;
    final unit = context.tr(_units[frequency]!);
    return DialogPanel(
      title: context.tr('自定义'),
      children: [
        NexioCard(
          color: context.chip,
          children: [
            OptionTile(
              '重复频率',
              frequency,
              _units,
              (v) => setState(() => frequency = v),
            ),
          ],
        ),
        gap,
        _LoopWheel(
          key: ValueKey(frequency),
          label: context.tr('重复间隔'),
          axis: frequency == 3 ? Axis.horizontal : Axis.vertical,
          initial: interval,
          min: 1,
          max: math.max(interval, _limits[frequency]!),
          format: (v) => '$v $unit',
          onChanged: (v) => intervals[frequency] = v,
        ),
        if (frequency != 1) gap,
        if (frequency == 2) weekGrid(weekdays, (next) => weekdays = next),
        if (frequency == 3) ...monthly(),
        if (frequency == 5) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, bottom: 6),
              child: Text(
                context.fmt('日期：%d 日（当前日）', [date.day]),
                style: TextStyle(fontSize: 13.5, color: context.summaryColor),
              ),
            ),
          ),
          grid(
            'months',
            12,
            6,
            months,
            context.repeatMonth,
            (next) => months = next,
          ),
        ],
        SheetActions(accept, top: 16),
      ],
    );
  }
}

class AgendaRepeatEndDialog extends StatefulWidget {
  const AgendaRepeatEndDialog(this.pattern, {super.key});
  final AgendaPattern pattern;
  @override
  State<AgendaRepeatEndDialog> createState() => _EndState();
}

class _EndState extends State<AgendaRepeatEndDialog> {
  AgendaPattern get rule => widget.pattern;
  late int mode = rule.until != null
      ? 1
      : rule.count > 0
      ? 2
      : 0;
  late int count = rule.count > 0 ? rule.count : 10;
  late DateTime last = rule.until ?? rule.anchor.addDays(365);
  NexioDateController? _calendar;

  NexioDateController get calendar => _calendar ??= NexioDateController(
    last,
    firstYear: rule.anchor.year,
    lastYear: math.max(rule.anchor.year + 20, last.year),
    wrapYear: true,
  );

  @override
  void dispose() {
    _calendar?.dispose();
    super.dispose();
  }

  void accept() {
    if (mode == 1 && calendar.value.isBefore(rule.anchor.date)) {
      context.toast('重复结束日期早于开始日期');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      if (mode == 1) 'until': calendar.value.iso,
      if (mode == 2) 'count': count,
    });
  }

  @override
  Widget build(BuildContext context) => DialogPanel(
    title: context.tr('结束重复'),
    children: [
      NexioCard(
        color: context.chip,
        children: [
          OptionTile('结束重复', mode, {
            0: '永不',
            1: context.repeatEndOnDateLabel(),
            2: context.repeatEndAfterCountLabel(),
          }, (v) => setState(() => mode = v)),
        ],
      ),
      if (mode != 0) gap,
      if (mode == 1 || _calendar != null)
        Offstage(
          offstage: mode != 1,
          child: DateWheels(controller: calendar),
        ),
      if (mode == 2)
        _LoopWheel(
          label: context.tr('重复次数'),
          initial: count,
          min: 1,
          max: 99,
          format: (v) => context.fmt('%d 次', [v]),
          onChanged: (v) => count = v,
        ),
      SheetActions(accept, top: 16),
    ],
  );
}

class _LoopWheel extends StatefulWidget {
  const _LoopWheel({
    super.key,
    required this.label,
    required this.initial,
    this.min = 0,
    required this.max,
    this.axis = Axis.vertical,
    required this.format,
    required this.onChanged,
  });
  final int initial, min, max;
  final Axis axis;
  final String label;
  final String Function(int) format;
  final ValueChanged<int> onChanged;
  @override
  State<_LoopWheel> createState() => _LoopWheelState();
}

class _LoopWheelState extends State<_LoopWheel> {
  late final picker = NexioPickerController(
    initial: widget.initial,
    min: widget.min,
    max: widget.max,
    wrap: true,
  );

  @override
  void dispose() {
    picker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NexioNumberPicker(
    controller: picker,
    label: widget.label,
    axis: widget.axis,
    itemHeight: 56,
    haptics: context.model.prefs.flag('haptic', true),
    format: widget.format,
    onChanged: widget.onChanged,
  );
}
