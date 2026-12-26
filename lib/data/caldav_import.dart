import 'dart:convert';
import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import '../domain/course.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'calendar.dart';
import 'dav.dart';

/// Freeze the target before any network I/O. Renaming or selecting a different
/// timetable is harmless, a change to course data or the clock is not.
class CalDavTarget {
  CalDavTarget(this.schedule)
    : _courses = List.of(schedule.courses),
      _drafts = List.of(schedule.drafts),
      _start = schedule.start,
      _weeks = schedule.weeks,
      _clock = jsonEncode(schedule.routine.data);

  final Schedule schedule;
  final List<Course> _courses;
  final List<CourseDraft> _drafts;
  final DateTime _start;
  final int _weeks;
  final String _clock;

  bool get fresh => _courses.isEmpty && _drafts.isEmpty;
  (DateTime, DateTime) window(DateTime today) => fresh
      ? (today.addDays(-120), today.addDays(240))
      : (_start.monday, _start.monday.addDays(_weeks * 7 - 1));

  bool get unchanged =>
      schedule.start == _start &&
      schedule.weeks == _weeks &&
      listEquals(_courses, schedule.courses) &&
      listEquals(_drafts, schedule.drafts) &&
      jsonEncode(schedule.routine.data) == _clock;
}

class CalDavPlan {
  CalDavPlan._(
    this.target,
    this.preview,
    this.courses,
    this.added,
    this.updated,
    this.removed,
  );
  final CalDavTarget target;
  final CalendarImport preview;
  final List<Course> courses;
  final int added, updated, removed;
  int get count => preview.schedule.courses.length;

  /// Server time and attendance win. Preserve local annotations first by ID,
  /// then by an unambiguous unchanged slot if a provider regenerated the UID.
  factory CalDavPlan.merge(CalDavTarget target, CalendarImport preview) {
    final incoming = preview.schedule.courses;
    if (incoming.isEmpty) throw const DavException('所选日历在学期范围内没有可导入的日程');
    final existing = target._courses;
    final merged = <Course>[];
    final previous = <String, Course>{};
    for (final c in existing) {
      if (c.id.startsWith('cdav_')) {
        previous[c.id] = c;
      } else {
        merged.add(c);
      }
    }
    final incomingIds = incoming.map((c) => c.id).toSet();
    final unmatched = <Record, Course?>{};
    for (final c in previous.values) {
      if (incomingIds.contains(c.id)) continue;
      unmatched.update(_slot(c), (_) => null, ifAbsent: () => c);
    }
    if (unmatched.isNotEmpty) {
      final seen = <Record>{};
      for (final course in incoming.where((c) => !previous.containsKey(c.id))) {
        final slot = _slot(course);
        if (!seen.add(slot)) unmatched.remove(slot);
      }
    }
    var added = 0, updated = 0;
    for (final c in incoming) {
      final old = previous.remove(c.id) ?? unmatched.remove(_slot(c));
      if (old == null) {
        added++;
        merged.add(c);
        continue;
      }
      previous.remove(old.id);
      final note = old.note.trim().isEmpty ? c.note : old.note;
      final notes = {...c.weekNotes, ...old.weekNotes};
      final changed =
          _time(c) != _time(old) ||
          !setEquals(c.weeks, old.weeks) ||
          old.note != note ||
          !mapEquals(old.weekNotes, notes);
      if (changed) updated++;
      merged.add(
        !changed && c.id == old.id
            ? old
            : c.copy(color: old.color, note: note, weekNotes: notes),
      );
    }
    return CalDavPlan._(
      target,
      preview,
      merged,
      added,
      updated,
      previous.length,
    );
  }

  static Record _time(Course c) => (
    c.name.trim(),
    c.day,
    c.first,
    c.last,
    c.custom?.start,
    c.custom?.end,
    c.room.trim(),
    c.teacher.trim(),
  );
  static Record _slot(Course c) {
    final weeks = c.weeks.toList()..sort();
    return (_time(c), weeks.first, weeks.last);
  }

  void apply() {
    if (!target.unchanged) throw const DavException('目标课表已更改，请重新导入');
    final s = target.schedule;
    if (target.fresh) {
      s.start = preview.schedule.start;
      s.weeks = preview.schedule.weeks;
    }
    s.courses = courses;
  }
}
