import '../domain/routine.dart';
import 'card_overlay.dart';
import 'clock_wheel.dart';
import 'kit.dart';

Future<({Span time, String name})?> editLessonTime(
  BuildContext context,
  Lesson lesson, {
  Lesson? base,
}) => showCardOverlay(
  context,
  (_) => GlassDialog.bottom(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: LessonSheet(lesson, base: base),
    ),
  ),
);

class LessonSheet extends StatefulWidget {
  const LessonSheet(this.item, {super.key, this.base});
  final Lesson item;
  final Lesson? base;
  @override
  State<LessonSheet> createState() => _LessonSheetState();
}

class _LessonSheetState extends State<LessonSheet> {
  late final start = ClockWheel(
    widget.item.span.start,
    step: 5,
    reset: widget.base?.span.start,
  );
  late final end = ClockWheel(
    widget.item.span.end,
    step: 5,
    reset: widget.base?.span.end,
  );
  late final name = TextEditingController(text: widget.item.name);
  late int length = widget.item.name.characters.length;
  String? error;

  @override
  void dispose() {
    name.dispose();
    start.dispose();
    end.dispose();
    super.dispose();
  }

  void save() {
    final a = start.value, b = end.value;
    if (a == b) {
      setState(() => error = '开始和结束时间不能相同');
      return;
    }
    Navigator.pop(context, (
      time: Span(a, b < a ? b + 1440 : b),
      name: name.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tooLong =
        widget.base == null && length > 2 && name.text != widget.item.name;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            context.fmt('第%d节时间设置', [widget.item.index]),
            style: heading,
            textAlign: TextAlign.center,
          ),
        ),
        if (widget.base == null)
          TextField(
            controller: name,
            textInputAction: TextInputAction.done,
            onChanged: (text) =>
                setState(() => length = text.characters.length),
            decoration: InputDecoration(
              filled: true,
              fillColor: context.chip,
              hintText: context.tr('自定义节次名称'),
              hintStyle: TextStyle(color: context.secondary, fontSize: 16),
              suffixIcon: Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '$length/2',
                    style: TextStyle(
                      color: tooLong ? Colors.red : context.secondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 17,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        const SizedBox(height: 12),
        ClockRangeFields(
          start,
          end,
          haptics: context.model.prefs.flag('haptic', true),
        ),
        if (widget.base case final base?)
          NexioTile(
            context.tr('恢复默认时间'),
            detail: base.span.toString(),
            onTap: () {
              start.reset(base.span.start);
              end.reset(base.span.end);
              setState(() => error = null);
            },
          ),
        if (error != null)
          Text(context.tr(error!), style: const TextStyle(color: Colors.red)),
        SheetActions(tooLong ? null : save, top: 12),
      ],
    );
  }
}
