import 'clock_wheel.dart';
import 'kit.dart';

/// The two values are committed together. Both controllers are read at the
/// instant of confirmation, including when a wheel is still coasting.
class SectionPicker extends StatefulWidget {
  const SectionPicker(this.first, this.last, this.count, {super.key});
  final int first, last, count;

  @override
  State<SectionPicker> createState() => _SectionPickerState();
}

class _SectionPickerState extends State<SectionPicker> {
  late final start = NexioPickerController(
    min: 1,
    max: widget.count,
    initial: widget.first,
  );
  late final end = NexioPickerController(
    min: 1,
    max: widget.count,
    initial: widget.last,
  );

  @override
  void dispose() {
    start.dispose();
    end.dispose();
    super.dispose();
  }

  void align(NexioPickerController source) {
    if (end.value >= start.value) return;
    (source == start ? end : start).jumpToValue(source.value);
  }

  Widget picker(NexioPickerController controller, String label) => Expanded(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.tr(label),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.secondary, fontSize: 13),
        ),
        smallGap,
        NexioNumberPicker(
          label: context.tr(label),
          controller: controller,
          itemHeight: 50,
          haptics: context.model.prefs.flag('haptic', true),
          textStyle: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w600,
            color: context.ink,
          ),
          onChanged: (_) => align(controller),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SheetTitle('选择上课节次'),
      Row(children: [picker(start, '开始'), picker(end, '结束')]),
      SheetActions(() {
        final a = start.value;
        Navigator.pop(context, (a, end.value.clamp(a, widget.count)));
      }, top: 16),
    ],
  );
}

enum EntryKind {
  course('添加课程', '编辑课程', '课程名称', '地点', '课程颜色', '请输入课程名称'),
  agenda('添加日程', '编辑日程', '名称', '地点', '日程颜色', '请输入日程名称'),
  exam('添加考试', '编辑考试', '科目', '考场', '考试颜色', '请填写考试科目');

  const EntryKind(
    this.create,
    this.edit,
    this.title,
    this.room,
    this.color,
    this.requiredName,
  );
  final String create, edit, title, room, color, requiredName;

  String? timeError(int start, int end) {
    if (this == exam && start >= end) return '结束时间须晚于开始时间，且不能跨天';
    return start == end ? '开始和结束时间不能相同' : null;
  }
}

class EntryTimePicker extends StatefulWidget {
  const EntryTimePicker(this.start, this.end, {super.key, required this.kind});
  final int start, end;
  final EntryKind kind;
  bool get agenda => kind != EntryKind.course;
  @override
  State<EntryTimePicker> createState() => _EntryTimePickerState();
}

class _EntryTimePickerState extends State<EntryTimePicker> {
  late final start = ClockWheel(widget.start, step: widget.agenda ? 1 : 5);
  late final end = ClockWheel(widget.end, step: widget.agenda ? 1 : 5);
  String? error;

  @override
  void dispose() {
    start.dispose();
    end.dispose();
    super.dispose();
  }

  void save() {
    final a = start.value, b = end.value;
    if (widget.kind.timeError(a, b) case final message?) {
      setState(() => error = message);
      return;
    }
    Navigator.pop(context, Span(a, b < a ? b + 1440 : b));
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SheetTitle(widget.agenda ? '选择时间' : '选择上课时间'),
      ClockRangeFields(
        start,
        end,
        agenda: widget.agenda,
        haptics: context.model.prefs.flag('haptic', true),
      ),
      if (error != null)
        Semantics(
          liveRegion: true,
          child: Text(
            context.tr(error!),
            style: const TextStyle(color: Colors.red),
          ),
        ),
      SheetActions(save, top: 16),
    ],
  );
}
