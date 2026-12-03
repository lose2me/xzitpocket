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
  late DateTime _start = _clamp(
    _earlier(_date(widget.initial.$1), _date(widget.initial.$2)),
  );
  late DateTime _end = _clamp(
    _later(_date(widget.initial.$1), _date(widget.initial.$2)),
  );
  int _editing = 0;
  DateTime? _calendarAnchor;

  static DateTime _date(DateTime date) =>
      DateTime(date.year, date.month, date.day);
  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
  DateTime _clamp(DateTime date) => _earlier(_later(date, _minimum), _today);
  DateTime get _selectedDate => _editing == 0 ? _start : _end;

  void _changeDate(DateTime date, {bool jumpToMonth = false}) {
    setState(() {
      if (jumpToMonth) _calendarAnchor = date;
      if (_editing == 0) {
        _start = date;
        _end = _later(date, _end);
      } else {
        _end = date;
        _start = _earlier(date, _start);
      }
    });
  }

  void _selectAll() => setState(() {
    _start = _minimum;
    _end = _today;
    _calendarAnchor = _selectedDate;
  });

  String _label(DateTime date) => '${date.year}/${date.month}/${date.day}';

  Future<void> _showMonthPicker() async {
    final selected = _selectedDate;
    final count =
        (_today.year - _minimum.year) * 12 + _today.month - _minimum.month;
    var month =
        (selected.year - _minimum.year) * 12 + selected.month - _minimum.month;
    DateTime dateFor(int index) =>
        DateTime(_minimum.year, _minimum.month + index);
    final picked = await showAppDialog<DateTime>(
      context: context,
      title: '选择月份',
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiuixNumberPicker(
              value: month,
              max: count,
              label: (index) =>
                  '${dateFor(index).year}年${dateFor(index).month}月',
              onValueChanged: (value) => setDialogState(() => month = value),
            ),
            AppButton(
              onPress: () {
                final target = dateFor(month);
                final lastDay = DateTime(target.year, target.month + 1, 0).day;
                Navigator.pop(
                  dialogContext,
                  _clamp(
                    DateTime(
                      target.year,
                      target.month,
                      selected.day.clamp(1, lastDay),
                    ),
                  ),
                );
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    if (mounted && picked != null) _changeDate(picked, jumpToMonth: true);
  }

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
                onPress: () => Navigator.pop(context, (_start, _end)),
                child: const Text('确定'),
              ),
            ),
          ],
        ),
      ),
    ),
    child: AppPageListView(
      maxWidth: AppLayout.formMaxWidth,
      children: [
        MiuixTabRow(
          tabs: const ['开始日期', '结束日期'],
          selectedTabIndex: _editing,
          onTabSelected: (index) => setState(() {
            _editing = index;
            _calendarAnchor = null;
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        MiuixCard(
          child: MiuixBasicComponent(
            title: '${_label(_start)} – ${_label(_end)}',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        MiuixDatePicker(
          key: ValueKey((_editing, _calendarAnchor)),
          initialDate: _calendarAnchor ?? _selectedDate,
          currentDate: _today,
          firstDate: _minimum,
          lastDate: _today,
          showOutOfMonthDays: false,
          onDateChanged: _changeDate,
          onHeaderTap: _showMonthPicker,
        ),
      ],
    ),
  );
}
