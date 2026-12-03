import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';

import 'app_components.dart';

DateTime studentHistoryStartDate(String? studentId, {DateTime? today}) {
  final current = today ?? DateTime.now();
  final currentDate = DateTime(current.year, current.month, current.day);
  final prefix = RegExp(r'^\s*(\d{2})').firstMatch(studentId ?? '');
  final shortYear = prefix == null ? null : int.tryParse(prefix.group(1)!);
  final year = (shortYear == null ? currentDate.year : 2000 + shortYear)
      .clamp(2000, currentDate.year)
      .toInt();
  final admissionStart = DateTime(year, 6, 1);
  return admissionStart.isAfter(currentDate) ? currentDate : admissionStart;
}

/// The latest month starts at the bottom. Scroll up for earlier months and
/// tap any two dates to choose the ordered range.
class AppDateRangeCalendarPage extends StatefulWidget {
  const AppDateRangeCalendarPage({
    super.key,
    required this.initial,
    required this.minDate,
  });

  final (DateTime, DateTime) initial;
  final DateTime minDate;

  @override
  State<AppDateRangeCalendarPage> createState() =>
      _AppDateRangeCalendarPageState();
}

class _AppDateRangeCalendarPageState extends State<AppDateRangeCalendarPage> {
  late final DateTime _today = _date(DateTime.now());
  late final DateTime _minimum = _earlier(_date(widget.minDate), _today);
  late (DateTime, DateTime) _range = _ordered(
    _clamp(widget.initial.$1),
    _clamp(widget.initial.$2),
  );
  DateTime? _pendingStart;

  static DateTime _date(DateTime date) =>
      DateTime(date.year, date.month, date.day);
  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  static (DateTime, DateTime) _ordered(DateTime a, DateTime b) =>
      a.isAfter(b) ? (b, a) : (a, b);

  DateTime _clamp(DateTime value) {
    final date = _date(value);
    return date.isBefore(_minimum) ? _minimum : _earlier(date, _today);
  }

  void _selectDay(DateTime day) {
    setState(() {
      final first = _pendingStart;
      _range = first == null ? (day, day) : _ordered(first, day);
      _pendingStart = first == null ? day : null;
    });
  }

  void _selectAll() => setState(() {
    _pendingStart = null;
    _range = (_minimum, _today);
  });

  @override
  Widget build(BuildContext context) => AppPage(
    title: '选择日期范围',
    footer: SafeArea(
      top: false,
      child: Padding(
        padding: AppLayout.pagePadding(
          context,
          top: AppSpacing.sm,
          bottom: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: AppButton(
                variant: AppButtonVariant.secondary,
                onPress: _selectAll,
                child: const Text('选择全部'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: AppButton(
                onPress: () => Navigator.pop(context, _range),
                child: const Text('确定'),
              ),
            ),
          ],
        ),
      ),
    ),
    child: AppContentFrame(
      maxWidth: AppLayout.formMaxWidth,
      topPadding: 0,
      bottomPadding: 0,
      child: ListView.builder(
        reverse: true,
        primary: false,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        itemCount:
            (_today.year - _minimum.year) * 12 +
            _today.month -
            _minimum.month +
            1,
        itemBuilder: (context, index) => Padding(
          padding: EdgeInsets.only(bottom: index == 0 ? 0 : AppSpacing.md),
          child: _CalendarMonth(
            month: DateTime(_today.year, _today.month - index),
            minimum: _minimum,
            today: _today,
            range: _range,
            onSelect: _selectDay,
          ),
        ),
      ),
    ),
  );
}

class _CalendarMonth extends StatelessWidget {
  const _CalendarMonth({
    required this.month,
    required this.minimum,
    required this.today,
    required this.range,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime minimum;
  final DateTime today;
  final (DateTime, DateTime) range;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final styles = MiuixTheme.of(context).textStyles;
    final colors = MiuixDatePickerColors.defaultColors(context);
    final leadingDays = month.weekday - DateTime.monday;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final weeks = (leadingDays + days + 6) ~/ 7;
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    return MiuixCard(
      insideMargin: MiuixDatePickerDefaults.insideMargin,
      child: Column(
        children: [
          SizedBox(
            height: MiuixDatePickerDefaults.headerHeight,
            child: Center(
              child: MiuixText(
                '${month.year}年${month.month}月',
                style: styles.title4,
                color: colors.headerColor,
              ),
            ),
          ),
          SizedBox(
            height: MiuixDatePickerDefaults.weekdayRowHeight,
            child: Row(
              children: [
                for (final (index, day) in weekdays.indexed)
                  Expanded(
                    child: Center(
                      child: MiuixText(
                        day,
                        style: styles.footnote1,
                        color: index >= 5
                            ? colors.weekendWeekdayColor
                            : colors.weekdayColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var week = 0; week < weeks; week++)
            SizedBox(
              height: MiuixDatePickerDefaults.cellHeight,
              child: Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _buildCell(
                        context,
                        week * 7 + column + 1 - leadingDays,
                        days,
                        colors,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    int day,
    int days,
    MiuixDatePickerColors colors,
  ) {
    if (day < 1 || day > days) return const SizedBox.shrink();
    final date = DateTime(month.year, month.month, day);
    final enabled = !date.isBefore(minimum) && !date.isAfter(today);
    final start = date == range.$1;
    final end = date == range.$2;
    final endpoint = start || end;
    final selected = !date.isBefore(range.$1) && !date.isAfter(range.$2);
    final isToday = date == today;
    final color = endpoint
        ? colors.selectedDayTextColor
        : !enabled
        ? colors.disabledDayColor
        : date.weekday >= DateTime.saturday
        ? colors.weekendDayColor
        : colors.dayColor;
    final onTap = enabled ? () => onSelect(date) : null;
    const circleSize = MiuixDatePickerDefaults.cellHeight - 8;
    final text = MiuixText(
      '$day',
      style: MiuixTheme.of(context).textStyles.body1,
      color: color,
      fontWeight: endpoint ? FontWeight.bold : FontWeight.w500,
    );
    return Semantics(
      label: '${month.year}年${month.month}月$day日',
      button: true,
      enabled: enabled,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (selected && !(start && end))
            Align(
              alignment: start
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: endpoint ? 0.5 : 1,
                child: SizedBox(
                  height: circleSize,
                  child: ColoredBox(
                    color: colors.selectedDayColor.withValues(alpha: 0.18),
                  ),
                ),
              ),
            ),
          MiuixPressable(
            enabled: enabled,
            onPressed: onTap,
            borderRadius: BorderRadius.circular(
              MiuixDatePickerDefaults.cellCornerRadius,
            ),
            child: Center(
              child: endpoint || isToday
                  ? Container(
                      width: circleSize,
                      height: circleSize,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: endpoint ? colors.selectedDayColor : null,
                        border: endpoint
                            ? null
                            : Border.all(color: colors.todayBorderColor),
                      ),
                      child: text,
                    )
                  : text,
            ),
          ),
        ],
      ),
    );
  }
}
