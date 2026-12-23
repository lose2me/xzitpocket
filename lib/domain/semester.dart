import 'dart:math' as math;
import 'course.dart';
import 'lanes.dart';
import 'schedule.dart';

/// One semester combines even, odd and disjoint week patterns. Show them
/// side by side instead of hiding the ones that are inactive this week.
class Semester {
  Semester(Schedule schedule) {
    final byDay = List.generate(7, (_) => <Interval<Course>>[]);
    final sections = schedule.routine.count;
    int total = sections;
    for (final course in schedule.courses) {
      if (course.custom == null) total = math.max(total, course.last);
    }
    final extras = <Course>[];
    for (final course in schedule.courses) {
      var start = course.first, end = course.last;
      if (course.custom case final time?) {
        final date = schedule.dateOf(
          course.weeks.isEmpty ? 1 : course.weeks.reduce(math.min),
          course.day,
        );
        final lessons = schedule.routine
            .lessons(date)
            .where((e) => time.intersects(e.span));
        if (lessons.isEmpty) {
          extras.add(course);
          continue;
        }
        start = lessons.first.index;
        end = lessons.last.index;
      }
      byDay[course.day - 1].add((item: course, start: start, end: end + 1));
    }
    // Early study and other custom times can fall entirely outside the
    // configured lessons. Give them a separate row with the exact interval.
    for (final course in extras) {
      byDay[course.day - 1].add((
        item: course,
        start: total + 1,
        end: total + 2,
      ));
    }
    final bands = [
      ...schedule.routine.counts,
      total - sections,
      if (extras.isNotEmpty) 1,
    ];
    int index = 0;
    for (final count in bands.where((n) => n > 0)) {
      if (index > 0) breaks.add(index);
      for (int i = 0; i < count; i++) {
        labels.add(++index > total ? '↗' : '$index');
      }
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
  final labels = <String>[];
  final breaks = <int>{};
  int maxLanes = 1;
}
