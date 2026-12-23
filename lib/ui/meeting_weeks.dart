import '../domain/lesson_conflicts.dart';
import 'kit.dart';

class MeetingWeeks extends StatelessWidget {
  const MeetingWeeks({
    super.key,
    required this.days,
    required this.selection,
    required this.conflicts,
    required this.onChanged,
  });

  final Set<int> days, selection;
  final List<LessonConflict> conflicts;
  final ValueChanged<Set<int>> onChanged;

  Widget choice(
    BuildContext context,
    String title,
    Iterable<int> options, {
    bool parity = false,
  }) {
    final target = options.toSet();
    final included = selection.isNotEmpty && target.containsAll(selection);
    final active = included && selection.length == target.length;
    return NexioCheckbox(
      value: active
          ? true
          : parity && included
          ? null
          : false,
      label: context.tr(title),
      haptics: context.model.prefs.flag('haptic', true),
      onTap: days.isEmpty || target.isEmpty
          ? null
          : () => onChanged(active ? {} : target),
    );
  }

  String hint(BuildContext context, LessonConflict conflict) {
    final comma = Strings.of(context) == 4 ? ', ' : '、';
    final message = context.fmt('与「%s」在第 %s 周重叠', [
      conflict.name,
      conflict.weeks.join(comma),
    ]);
    return days.length == 1
        ? message
        : '${context.weekday(conflict.day)} $message';
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final total = model.schedule.weeks;
    final all = [for (int i = 1; i <= total; i++) i];
    return IgnorePointer(
      ignoring: days.isEmpty,
      child: AnimatedOpacity(
        opacity: days.isEmpty ? .5 : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        child: NexioCard(
          color: context.card.withValues(alpha: .75),
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 7,
              runSpacing: 8,
              children: [
                Text(context.tr('上课周次'), style: heading),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    choice(context, '全部', all),
                    choice(
                      context,
                      '单周',
                      all.where((i) => i.isOdd),
                      parity: true,
                    ),
                    choice(
                      context,
                      '双周',
                      all.where((i) => i.isEven),
                      parity: true,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            NexioRangeGrid(
              key: const ValueKey('course-weeks'),
              count: total,
              columns: 6,
              selection: selection,
              haptics: model.prefs.flag('haptic', true),
              label: (i) => '$i',
              onChanged: onChanged,
            ),
            if (conflicts.isNotEmpty) ...[
              smallGap,
              Text(
                conflicts.map((item) => hint(context, item)).join('\n'),
                key: const ValueKey('lesson-conflicts'),
                style: TextStyle(
                  fontSize: 12,
                  color: context.ink.withValues(alpha: .60),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
