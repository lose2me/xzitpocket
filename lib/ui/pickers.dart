import 'app_context.dart';
import 'clock_wheel.dart';
import 'dialogs.dart';

Future<int?> wheel(
  BuildContext context,
  String title,
  int current,
  int min,
  int max, {
  String Function(int)? format,
  String Function(int)? preview,
}) async {
  final list = await wheels(context, title, [
    (label: '', current: current, min: min, max: max, format: format),
  ], preview: preview);
  return list?.single;
}

typedef WheelSpec = ({
  String label,
  int current,
  int min,
  int max,
  String Function(int)? format,
});
Future<List<int>?> wheels(
  BuildContext context,
  String title,
  List<WheelSpec> items, {
  String? note,
  String Function(int)? preview,
}) => pickerDialog(context, title, _Wheels(items, note, preview));

class _Wheels extends StatefulWidget {
  const _Wheels(this.items, this.note, this.preview);
  final String Function(int)? preview;
  final List<WheelSpec> items;
  final String? note;
  @override
  State<_Wheels> createState() => _WheelState();
}

class _WheelState extends State<_Wheels> {
  late final controls = [
    for (final s in widget.items)
      NexioPickerController(min: s.min, max: s.max, initial: s.current),
  ];
  @override
  void dispose() {
    for (final controller in controls) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final compact = widget.preview != null || widget.note != null;
    final caption = TextStyle(fontSize: 13, color: context.actionColor);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (int p = 0; p < items.length; p++)
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (items[p].label.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 12),
                        child: Text(
                          context.tr(items[p].label),
                          style: caption,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    NexioNumberPicker(
                      controller: controls[p],
                      onChanged: widget.preview == null
                          ? null
                          : (_) => setState(() {}),
                      haptics: context.model.prefs.flag('haptic', true),
                      label: context.tr(items[p].label),
                      format: items[p].format,
                      itemHeight: compact ? 50 : 60,
                      textStyle: TextStyle(
                        color: context.ink,
                        fontSize: items[p].format == null ? 28 : 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (widget.preview case final preview?)
          Text(
            preview(controls.first.value),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: context.summaryColor),
          ),
        if (widget.note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(context.tr(note), style: caption),
          ),
        SheetActions(
          () => Navigator.pop(context, [for (final c in controls) c.value]),
          top: compact ? 16 : 20,
        ),
      ],
    );
  }
}

Future<int?> pickTime(
  BuildContext context,
  int initial, {
  String title = '上课时间',
  int step = 1,
}) => pickerDialog(context, title, _TimeSheet(initial, title, step));

class _TimeSheet extends StatefulWidget {
  const _TimeSheet(this.initial, this.title, this.step);
  final int initial, step;
  final String title;
  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late final clock = ClockWheel(widget.initial, step: widget.step);
  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Row(
          children: clock.fields(
            context,
            widget.title,
            textStyle: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w600,
              color: context.ink,
            ),
            haptics: context.model.prefs.flag('haptic', true),
          ),
        ),
      ),
      SheetActions(() => Navigator.pop(context, clock.value), top: 12),
    ],
  );
}
