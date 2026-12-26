import 'dart:math' as math;
import 'app_context.dart';
import 'dialogs.dart';

Future<DateTime?> pickDate(
  BuildContext context,
  DateTime initial, {
  String? help,
  bool annual = false,
}) => sheet<DateTime>(
  context,
  _DateSheet(initial, help ?? '选择日期', annual: annual),
);

class _DateSheet extends StatefulWidget {
  const _DateSheet(this.initial, this.title, {required this.annual});
  final DateTime initial;
  final String title;
  final bool annual;

  @override
  State<_DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<_DateSheet> {
  late final date = NexioDateController(
    widget.annual
        ? DateTime(2000, widget.initial.month, widget.initial.day)
        : widget.initial,
    firstYear: math.min(1900, widget.initial.year),
    lastYear: math.max(2200, widget.initial.year),
  );

  @override
  void dispose() {
    date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3, bottom: 10),
          child: Text(
            context.tr(widget.title),
            style: heading,
            textAlign: TextAlign.center,
          ),
        ),
        DateWheels(
          controller: date,
          showYear: !widget.annual,
          itemHeight: ((height - 180) / 3).clamp(42.0, 60.0),
        ),
        SheetActions(() => Navigator.pop(context, date.value), top: 12),
      ],
    );
  }
}

class DateWheels extends StatelessWidget {
  const DateWheels({
    super.key,
    required this.controller,
    this.showYear = true,
    this.itemHeight = 60,
  });
  final NexioDateController controller;
  final bool showYear;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    final english = Strings.of(context) == 4;
    final haptic = context.model.prefs.flag('haptic', true);
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    // Calendar units differ from duration units and weekday abbreviations.
    String label(NexioDateField field) => switch (field) {
      NexioDateField.year => english ? 'Year' : '年',
      NexioDateField.month => english ? 'Month' : '月',
      NexioDateField.day => english ? 'Day' : '日',
    };
    return NexioDatePicker(
      controller: controller,
      haptics: haptic,
      showYear: showYear,
      itemHeight: itemHeight,
      label: label,
      format: (field, number) => english
          ? (field == NexioDateField.month ? months[number - 1] : '$number')
          : '$number${label(field)}',
    );
  }
}
