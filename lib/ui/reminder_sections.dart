import '../domain/reminder_sections.dart';
import 'kit.dart';

/// All three wheels are staged together. Dismissal never reschedules alarms.
class ReminderSectionSheet extends StatefulWidget {
  const ReminderSectionSheet({
    super.key,
    required this.sections,
    required this.before,
  });
  final ReminderSections sections;
  final int before;
  @override
  State<ReminderSectionSheet> createState() => _ReminderSectionState();
}

class _ReminderSectionState extends State<ReminderSectionSheet> {
  late final minutes = NexioPickerController(
    initial: widget.before,
    min: widget.before == 0 ? 0 : 1,
    max: widget.before > 60 ? 180 : 60,
    wrap: true,
  );
  late final start = NexioPickerController(
    initial: widget.sections.first,
    min: 1,
    max: widget.sections.count,
  );
  late int first = widget.sections.first;
  late int last = widget.sections.last == 0
      ? widget.sections.count
      : widget.sections.last;

  @override
  void dispose() {
    minutes.dispose();
    start.dispose();
    super.dispose();
  }

  void save() {
    final a = start.value;
    final b = last.clamp(a, widget.sections.count);
    Navigator.pop(context, <String, dynamic>{
      'before': minutes.value,
      'beforeFirst': a,
      'beforeLast': b == widget.sections.count ? 0 : b,
    });
  }

  @override
  Widget build(BuildContext context) {
    final haptic = context.model.prefs.flag('haptic', true);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetTitle('下节课提醒设置'),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                context.tr('提前'),
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 17, color: context.secondary),
              ),
            ),
            Flexible(
              flex: 2,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: NexioNumberPicker(
                  controller: minutes,
                  itemHeight: 44,
                  haptics: haptic,
                  label: context.tr('提前提醒时间'),
                  format: (v) => context.fmt('%d分钟', [v]),
                ),
              ),
            ),
            Flexible(
              child: Text(
                context.tr('提醒'),
                style: TextStyle(fontSize: 17, color: context.secondary),
              ),
            ),
          ],
        ),
        Divider(height: 24, color: context.chip),
        Row(
          children: [
            Expanded(
              child: NexioNumberPicker(
                controller: start,
                itemHeight: 44,
                haptics: haptic,
                label: context.tr('开始节次'),
                format: (v) => context.fmt('第%d节', [v]),
                onChanged: (v) => setState(() {
                  first = v;
                  if (last < first) last = first;
                }),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                '-',
                style: TextStyle(color: context.secondary, fontSize: 20),
              ),
            ),
            Expanded(
              child: _LastSection(
                key: ValueKey(first),
                min: first,
                max: widget.sections.count,
                initial: last,
                onChanged: (value) => last = value,
              ),
            ),
          ],
        ),
        smallGap,
        Text(
          context.tr('提醒上课时间在「起始节上课 ~ 结束节下课」\n之间的课程（含自定义时间的课）'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: context.secondary),
        ),
        SheetActions(save, top: 16),
      ],
    );
  }
}

// Recreate just the dependent wheel when the first selectable period moves.
class _LastSection extends StatefulWidget {
  const _LastSection({
    super.key,
    required this.min,
    required this.max,
    required this.initial,
    required this.onChanged,
  });
  final int min, max, initial;
  final ValueChanged<int> onChanged;
  @override
  State<_LastSection> createState() => _LastSectionState();
}

class _LastSectionState extends State<_LastSection> {
  late final picker = NexioPickerController(
    min: widget.min,
    max: widget.max,
    initial: widget.initial,
  );
  @override
  void dispose() {
    picker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NexioNumberPicker(
    controller: picker,
    itemHeight: 44,
    haptics: context.model.prefs.flag('haptic', true),
    label: context.tr('结束节次'),
    format: (v) => context.fmt('第%d节', [v]),
    onChanged: widget.onChanged,
  );
}

class InClassTimingSheet extends StatefulWidget {
  const InClassTimingSheet(this.timing, {super.key});
  final InClassTiming timing;
  @override
  State<InClassTimingSheet> createState() => _InClassTimingState();
}

class _InClassTimingState extends State<InClassTimingSheet> {
  late final mode = NexioPickerController(
    max: 1,
    initial: widget.timing.beforeEnd ? 1 : 0,
  );
  late final minutes = NexioPickerController(
    initial: widget.timing.minutes,
    max: widget.timing.minutes > 60 ? 180 : 60,
    wrap: true,
  );
  @override
  void dispose() {
    mode.dispose();
    minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final haptics = context.model.prefs.flag('haptic', true);
    final beforeEnd = mode.value == 1;
    void changed(int value) => setState(() {});
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetTitle('提醒时机'),
        Row(
          children: [
            Expanded(
              child: NexioNumberPicker(
                label: context.tr('提醒时机'),
                controller: mode,
                format: (v) => context.tr(v == 0 ? '全程' : '距下课'),
                haptics: haptics,
                itemHeight: 48,
                onChanged: changed,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: NexioNumberPicker(
                label: context.tr('距下课'),
                controller: minutes,
                enabled: beforeEnd,
                haptics: haptics,
                itemHeight: 48,
                onChanged: changed,
                format: (v) => context.fmt('%d分钟', [v]),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          !beforeEnd
              ? context.tr('全程显示课中进度')
              : minutes.value == 0
              ? context.tr('仅在下课时提醒一次')
              : context.fmt('距下课 %d 分钟开始显示', [minutes.value]),
          style: TextStyle(color: context.secondary, fontSize: 14),
          textAlign: TextAlign.center,
        ),
        SheetActions(
          () => Navigator.pop(
            context,
            InClassTiming(mode.value == 1, minutes.value),
          ),
          top: 12,
        ),
      ],
    );
  }
}
