import 'package:flutter/widgets.dart';
import 'package:nexio_ui/nexio_ui.dart';
import '../domain/values.dart';
import 'locale.dart';

class ClockWheel {
  ClockWheel(int value, {int step = 1, int? reset})
    : assert(step > 0 && step <= 60),
      minutes = ({
        for (int i = 0; i < 60; i += step) i,
        value % 60,
        if (reset != null) reset % 60,
      }.toList()..sort()),
      hour = NexioPickerController(
        max: 23,
        initial: value % 1440 ~/ 60,
        wrap: true,
      ) {
    minute = NexioPickerController(
      max: minutes.length - 1,
      initial: minutes.indexOf(value % 60),
      wrap: true,
    );
  }
  final List<int> minutes;
  final NexioPickerController hour;
  late final NexioPickerController minute;
  int get value => hour.value * 60 + minutes[minute.value];
  void reset(int to) {
    hour.jumpToValue(to % 1440 ~/ 60);
    minute.jumpToValue(minutes.indexOf(to % 60));
  }

  void dispose() {
    hour.dispose();
    minute.dispose();
  }

  List<Widget> fields(
    BuildContext context,
    String name, {
    required bool haptics,
    TextStyle? textStyle,
  }) => [
    Expanded(
      child: NexioNumberPicker(
        haptics: haptics,
        textStyle: textStyle,
        controller: hour,
        format: digits,
        label: '${context.tr(name)} ${context.tr('小时')}',
      ),
    ),
    const Text(
      ':',
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
    Expanded(
      child: NexioNumberPicker(
        haptics: haptics,
        textStyle: textStyle,
        controller: minute,
        format: (i) => digits(minutes[i]),
        label: '${context.tr(name)} ${context.tr('分钟')}',
      ),
    ),
  ];
}

class ClockRangeFields extends StatelessWidget {
  const ClockRangeFields(
    this.start,
    this.end, {
    super.key,
    this.agenda = false,
    required this.haptics,
  });
  final ClockWheel start, end;
  final bool agenda, haptics;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ...start.fields(context, agenda ? '开始时间' : '上课时间', haptics: haptics),
      const Text(
        '-',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      ...end.fields(context, agenda ? '结束时间' : '下课时间', haptics: haptics),
    ],
  );
}
