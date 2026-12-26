import 'dart:convert';
import 'package:flutter/foundation.dart' show listEquals;
import '../domain/course.dart';
import '../domain/schedule.dart';

/// Freeze the inputs used for mapping imported courses while the user
/// reviews a file or waits for a network response.
class ImportTarget {
  ImportTarget(this.schedule)
    : courses = List.of(schedule.courses),
      _drafts = List.of(schedule.drafts),
      start = schedule.start,
      weeks = schedule.weeks,
      _settings = _snapshot(schedule);

  final Schedule schedule;
  final List<Course> courses;
  final List<CourseDraft> _drafts;
  final DateTime start;
  final int weeks;
  final String _settings;

  static String _snapshot(Schedule s) => jsonEncode([
    s.routine.data,
    s.options,
    s.holidays,
    s.rules,
    s.smartWeekend,
    s.showInactive,
  ]);

  bool get fresh => courses.isEmpty && _drafts.isEmpty;

  bool get unchanged =>
      schedule.start == start &&
      schedule.weeks == weeks &&
      listEquals(courses, schedule.courses) &&
      listEquals(_drafts, schedule.drafts) &&
      _snapshot(schedule) == _settings;
}
