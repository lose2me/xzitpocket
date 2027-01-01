import 'course.dart';
import 'routine.dart';
import 'schedule.dart';
import 'values.dart';

typedef LessonConflict = ({int day, String name, List<int> weeks});
typedef _Day = ({List<Lesson> lessons, List<Occurrence> classes});

/// One index per open editor. Dragging across the week grid resolves each
/// teaching date once, with the same holidays and seasonal times as the board.
class LessonConflicts {
  LessonConflicts(this.schedule);

  final Schedule schedule;
  final _cache = <(int, int), List<_Day>>{};

  List<_Day> _load(int week, int day) {
    final target = schedule.dateOf(week, day);
    final dates = {
      target,
      if (schedule.options.flag('holidays', true))
        for (final h in schedule.holidays)
          if (h.follow == target) h.start,
    };
    final result = <_Day>[];
    for (final date in dates) {
      final current = schedule.day(date);
      final classes = current
          .entries(includeSpecial: false)
          .where((item) => item.week == week && item.course!.day == day)
          .toList();
      if (classes.isNotEmpty) {
        result.add((lessons: current.lessons, classes: classes));
      }
    }
    return result;
  }

  List<LessonConflict> check({
    required Set<int> days,
    required Set<int> weeks,
    required int first,
    required int last,
    Span? custom,
    String? editing,
  }) {
    if (weeks.isEmpty || days.isEmpty || (custom == null && first == 0)) {
      return [];
    }
    final byWeek = weeks.toList()..sort();
    final found = <LessonConflict>[];
    for (final day in days.toList()..sort()) {
      final byName = <String, Set<int>>{};
      for (final week in byWeek) {
        final dates = _cache.putIfAbsent((week, day), () => _load(week, day));
        for (final date in dates) {
          final span = custom ?? Course.sectionRange(date.lessons, first, last);
          if (span == null) continue;
          for (final item in date.classes) {
            if (item.id != editing && span.intersects(item.span)) {
              (byName[item.title] ??= {}).add(week);
            }
          }
        }
      }
      for (final entry in byName.entries) {
        found.add((day: day, name: entry.key, weeks: entry.value.toList()));
      }
    }
    return found;
  }
}
