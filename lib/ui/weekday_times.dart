import '../domain/routine.dart';
import 'kit.dart';
import 'lesson_time.dart';
import 'operation.dart';
import 'routine_overlap.dart';

/// Changes are staged inside the seasonal editor. Both back buttons discard
/// their own draft, so copying Friday's times never mutates another plan.
class WeekdayTimesPage extends StatefulWidget {
  const WeekdayTimesPage(this.plan, {super.key});
  final Routine plan;
  @override
  State<WeekdayTimesPage> createState() => _WeekdayTimesState();
}

class _WeekdayTimesState extends State<WeekdayTimesPage> {
  late final draft = Routine(widget.plan.data);
  late final base = draft.lessons();
  late int day = draft.customDays.firstOrNull ?? 1;
  Json get edits => object(object(draft.data['weekdayTimes'])['$day']);
  FormatException? get conflict {
    try {
      draft.validate();
      return null;
    } on FormatException catch (e) {
      return e;
    }
  }

  Future<void> edit(Lesson lesson) async {
    final original = base[lesson.index - 1];
    final item = await editLessonTime(context, lesson, base: original);
    if (item == null || !mounted) return;
    final next = edits;
    if (item.time.toString() == original.span.toString()) {
      next.remove(lesson.key);
    } else {
      next[lesson.key] = item.time.toString();
    }
    setState(() => draft.setDay(day, next));
  }

  Future<void> copy() async {
    final target = await choose(context, '复制到', {
      for (int i = 1; i <= 7; i++)
        if (i != day) i: context.weekday(i),
    });
    if (target == null || !mounted) return;
    if (draft.customDays.contains(target) &&
        !await confirm(
          context,
          '复制上课时间',
          context.fmt('将覆盖%s已有的调整。', [context.weekday(target)]),
          ok: '复制',
        )) {
      return;
    }
    if (mounted) {
      setState(() {
        draft.setDay(target, edits);
        day = target;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lessons = draft.lessons(null, day);
    final changes = edits;
    final error = conflict;
    return PageShell(
      '按星期调整',
      close: true,
      actions: [
        PageAction(NexioSymbol.ok, '保存', () {
          if (error is SectionOverlap) {
            showSectionConflict(context, error);
            return;
          }
          if (error != null) {
            context.toast(error.message);
            return;
          }
          Navigator.pop(context, object(draft.data['weekdayTimes']));
        }),
      ],
      children: [
        Segments(
          [for (int i = 1; i <= 7; i++) context.weekday(i, short: true)],
          day - 1,
          (value) => setState(() => day = value + 1),
        ),
        if (error != null)
          Note(
            error is SectionOverlap
                ? sectionConflictText(context, error)
                : error.message,
          ),
        for (int i = 0; i < 3; i++)
          if (lessons.any((l) => l.period == i)) ...[
            NexioSection('${context.weekday(day)} ${context.tr(periods[i])}'),
            NexioCard(
              children: [
                for (final lesson in lessons.where((l) => l.period == i))
                  NexioTile(
                    lesson.name.isEmpty
                        ? context.fmt('第%d节', [lesson.index])
                        : lesson.name,
                    detail: lesson.span.toString(),
                    subtitle: changes.containsKey(lesson.key)
                        ? context.fmt('默认 %s', [base[lesson.index - 1].span])
                        : null,
                    onTap: () => edit(lesson),
                  ),
              ],
            ),
          ],
        if (changes.isNotEmpty) ...[
          gap,
          NexioCard(
            children: [
              NexioTile(context.tr('复制到'), onTap: copy),
              NexioTile(
                context.tr('恢复当天默认时间'),
                onTap: () => setState(() => draft.setDay(day, {})),
              ),
            ],
          ),
        ],
        const Note('未调整的节次跟随当前作息方案。'),
      ],
    );
  }
}
