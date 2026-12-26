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
  final list = await sheet<List<int>>(
    context,
    _Wheels(
      title,
      [(label: '', current: current, min: min, max: max, format: format)],
      null,
      preview: preview,
    ),
  );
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
}) => sheet<List<int>>(context, _Wheels(title, items, note));

class _Wheels extends StatefulWidget {
  const _Wheels(this.title, this.items, this.note, {this.preview});
  final String Function(int)? preview;
  final String title;
  final List<WheelSpec> items;
  final String? note;
  @override
  State<_Wheels> createState() => _WheelState();
}

class _WheelState extends State<_Wheels> {
  late int selected = widget.items.first.current;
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.preview == null)
          SheetTitle(widget.title)
        else
          Text(
            context.tr(widget.title),
            style: heading,
            textAlign: TextAlign.center,
          ),
        Row(
          children: [
            for (int p = 0; p < items.length; p++)
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (items[p].label.isNotEmpty)
                      Text(
                        context.tr(items[p].label),
                        style: TextStyle(color: context.secondary),
                      ),
                    NexioNumberPicker(
                      controller: controls[p],
                      onChanged: widget.preview == null
                          ? null
                          : (v) => setState(() => selected = v),
                      haptics: context.model.prefs.flag('haptic', true),
                      label: context.tr(items[p].label),
                      format: items[p].format,
                      itemHeight: widget.preview == null ? 56 : 50,
                      textStyle: TextStyle(
                        color: context.ink,
                        fontSize: items[p].format == null ? 23 : 19,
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
            preview(selected),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: context.ink.withValues(alpha: .6),
            ),
          ),
        if (widget.note != null)
          Text(
            context.tr(widget.note!),
            style: TextStyle(color: context.secondary),
          ),
        SheetActions(
          () => Navigator.pop(context, [
            for (int i = 0; i < controls.length; i++) controls[i].value,
          ]),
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
}) async {
  return sheet<int>(context, _TimeSheet(initial, title, step));
}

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
      SheetTitle(widget.title),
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
