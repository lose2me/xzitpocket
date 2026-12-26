import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import '../domain/course.dart';
import '../domain/values.dart';
import 'calendar.dart';
import 'dav.dart';
import 'import_target.dart';

extension CalDavRange on ImportTarget {
  (DateTime, DateTime) window(DateTime today) => fresh
      ? (today.addDays(-120), today.addDays(240))
      : (start.monday, start.monday.addDays(weeks * 7 - 1));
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
  final ImportTarget target;
  final CalendarImport preview;
  final List<Course> courses;
  final int added, updated, removed;
  int get count => preview.schedule.courses.length;

  /// Server time and attendance win. Preserve local annotations first by ID,
  /// then by an unambiguous unchanged slot if a provider regenerated the UID.
  factory CalDavPlan.merge(ImportTarget target, CalendarImport preview) {
    final incoming = preview.schedule.courses;
    if (incoming.isEmpty) throw const DavException('所选日历在学期范围内没有可导入的日程');
    final existing = target.courses;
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
