import 'dart:math' as math;
import 'course.dart';
import 'lanes.dart';
import 'schedule.dart';

/// One semester combines even, odd and disjoint week patterns. Show them
/// side by side instead of hiding the ones that are inactive this week.
class Semester {
  Semester(Schedule schedule) {
    final byDay = List.generate(7, (_) => <Interval<Course>>[]);
    final configured = schedule.routine.count;
    int total = configured;
    for (final course in schedule.courses) {
      if (course.custom == null) total = math.max(total, course.last);
    }
    // An extra row belongs in the gap preceding, between or after lessons.
    // Positions of numbered sections are shared by all seven weekdays.
    final gaps = <int, List<Course>>{};
    final spans = <({Course item, int first, int last})>[];
    for (final course in schedule.courses) {
      final time = course.custom;
      if (time == null) {
        spans.add((item: course, first: course.first, last: course.last));
        continue;
      }
      final date = schedule.dateOf(
        course.weeks.isEmpty ? 1 : course.weeks.reduce(math.min),
        course.day,
      );
      final lessons = schedule.routine.lessons(date);
      final first = lessons.indexWhere((e) => e.span.end > time.start);
      if (first == -1 || lessons[first].span.start >= time.end) {
        (gaps[first == -1 ? total : first] ??= []).add(course);
      } else {
        final last = lessons.lastIndexWhere((e) => e.span.start < time.end);
        spans.add((item: course, first: first + 1, last: last + 1));
      }
    }

    final rows = <int>[0];
    void gapAfter(int section) {
      final courses = gaps[section];
      if (courses == null) return;
      if (section == total && section > 0) breaks.add(sections.length);
      sections.add(null);
      for (final course in courses) {
        byDay[course.day - 1].add((
          item: course,
          start: sections.length,
          end: sections.length + 1,
        ));
      }
    }

    gapAfter(0);
    for (final count in [...schedule.routine.counts, total - configured]) {
      if (count == 0) continue;
      if (sections.isNotEmpty) breaks.add(sections.length);
      for (int i = 0; i < count; i++) {
        sections.add(rows.length);
        rows.add(sections.length);
        gapAfter(rows.length - 1);
      }
    }
    for (final span in spans) {
      if (span.item.custom != null && span.first == span.last) {
        timedRows.add(rows[span.first] - 1);
      }
      byDay[span.item.day - 1].add((
        item: span.item,
        start: rows[span.first],
        end: rows[span.last] + 1,
      ));
    }
    for (final courses in byDay) {
      final lanes = partition(courses);
      for (final lane in lanes) {
        maxLanes = math.max(maxLanes, lane.count);
      }
      days.add(lanes);
    }
  }
  final days = <List<Lane<Course>>>[];

  /// A null entry is a clock-time row between numbered sections.
  final sections = <int?>[];
  final breaks = <int>{};
  final timedRows = <int>{};
  int maxLanes = 1;
}
