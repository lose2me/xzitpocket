import 'agenda.dart';
import 'course.dart';
import 'schedule.dart';
import 'values.dart';

/// Moving one meeting separates just that week. The note follows the meeting
/// and cannot reappear if the old week is later re-enabled.
extension Reschedule on Schedule {
  /// A drag changes one meeting. Rejoin an existing series only when its
  /// slot is free in the target week and no appearance or notes would be lost.
  /// Keep independent courses at an occupied destination.
  Course? moveMeeting(
    Occurrence event,
    DateTime to, {
    int? first,
    int? last,
    Span? time,
  }) {
    final source = event.course;
    if (source == null ||
        event.cancelled ||
        event.inactive ||
        !courses.contains(source)) {
      throw const FormatException('课程已变化，请重新选择');
    }
    final draft = _withCourses([...courses]);
    final moved = draft.replaceMeeting(
      event,
      destination: to,
      first: first,
      last: last,
      time: time,
    )!;
    final week = moved.weeks.single;
    final sameSlot = _matchesSlot(source, moved);
    if (sameSlot && source.weeks.contains(week)) return null;
    bool canJoin(Course other) =>
        other != moved &&
        !other.weeks.contains(week) &&
        !other.weekNotes.containsKey(week) &&
        _matchesSlot(other, moved) &&
        other.name == moved.name &&
        other.teacher == moved.teacher &&
        other.room == moved.room &&
        other.note == moved.note &&
        other.color == moved.color;

    final next = draft.courses;
    // Prefer the source series on a same-slot move across weeks. A
    // different course with the same name may share these coordinates.
    final existing = sameSlot && source.weeks.length > 1
        ? next.indexWhere((c) => c.id == source.id && canJoin(c))
        : next.indexWhere(canJoin);
    var result = moved;
    if (existing >= 0) {
      final series = next[existing];
      result = series.copy(
        weeks: ({...series.weeks, week}.toList()..sort()),
        weekNotes: {...series.weekNotes, ...moved.weekNotes},
      );
      next[existing] = result;
      next.remove(moved);
    }
    courses = next;
    return result;
  }

  static bool _matchesSlot(Course a, Course b) {
    if (a.day != b.day) return false;
    if (a.custom == null && b.custom == null) {
      return a.first == b.first && a.last == b.last;
    }
    return a.custom?.start == b.custom?.start && a.custom?.end == b.custom?.end;
  }

  Course? replaceMeeting(
    Occurrence event, {
    DateTime? destination,
    int? first,
    int? last,
    Span? time,
    bool all = false,
  }) {
    final index = courses.indexWhere((c) => c.id == event.course?.id);
    if (index < 0 || event.source != name) {
      throw const FormatException('课程已变化，请重新选择');
    }
    final c = courses[index];
    if (!all && !c.weeks.contains(event.week)) {
      throw const FormatException('这周没有这门课程');
    }
    final split = !all && c.weeks.length > 1;
    Course? moved;
    if (destination != null) {
      if (holidayOn(event.date)?.follow != null ||
          holidayOn(destination)?.follow != null) {
        throw const FormatException('请先检查两天的调休安排，避免影响其他日期');
      }
      final week = weekAt(destination);
      if (week < 1 || week > weeks || isPause(destination)) {
        throw const FormatException('所选日期不在本学期');
      }
      final a = first ?? c.first;
      final b = last ?? a + c.last - c.first;
      final custom = time ?? (first == null ? c.custom : null);
      if (custom == null && (a < 1 || b < a || b > routine.count)) {
        throw const FormatException('超过当日节次数');
      }
      final repeat = all && c.weeks.length > 1;
      moved = Course(
        id: split ? null : c.id,
        name: c.name,
        day: destination.weekday,
        first: a,
        last: b,
        custom: custom,
        weeks: repeat ? c.weeks : {week},
        weekNotes: repeat
            ? c.weekNotes
            : {
                if (c.weekNotes.containsKey(event.week))
                  week: c.weekNotes[event.week]!,
              },
        color: c.color,
        room: c.room,
        teacher: c.teacher,
        note: c.note,
      );
      if (!repeat && !_canTeach(destination, moved)) {
        throw const FormatException('目标日期停课，请先检查调休和节次排除规则');
      }
    }
    courses.replaceRange(index, index + 1, [
      if (split)
        c.copy(
          weeks: c.weeks.difference({event.week}),
          weekNotes: {...c.weekNotes}..remove(event.week),
        ),
      ?moved,
    ]);
    return moved;
  }

  Schedule _withCourses(List<Course> copy) => Schedule(
    name: name,
    start: start,
    weeks: weeks,
    routine: routine,
    holidays: holidays,
    options: options,
    rules: rules,
    courses: copy,
  );

  bool _canTeach(DateTime date, Course c) =>
      _withCourses([c]).on(date).any((e) => e.course == c);

  /// Stage all changes against one snapshot. Nothing is mutated on a partial
  /// failure (for example, moving into a holiday with only evening classes).
  DayMove planDayMove(
    DateTime from,
    DateTime to, {
    List<Agenda> agenda = const [],
  }) {
    if (from.date == to.date) throw const FormatException('请选择两个不同日期');
    final meetings = on(from).where((e) => e.course != null).toList();
    if (meetings.isEmpty) throw const FormatException('原日期没有可移动的课程');
    final existing = on(to, agenda: agenda);
    final draft = _withCourses([...courses]);
    final moved = {
      for (final meeting in meetings)
        draft.replaceMeeting(meeting, destination: to)!,
    };
    final arrivals = draft
        .on(to)
        .where((e) => moved.contains(e.course))
        .toList();
    if (arrivals.length != meetings.length) {
      throw const FormatException('课程已变化，请重新选择');
    }
    final conflicts = <String>{
      for (final e in existing)
        if (arrivals.any((a) => a.span.intersects(e.span))) e.title,
    };
    return DayMove._(this, [...courses], draft.courses, arrivals, conflicts);
  }
}

class DayMove {
  DayMove._(
    this._source,
    this._before,
    this._after,
    this.arrivals,
    this.conflicts,
  );
  final Schedule _source;
  final List<Course> _before, _after;
  final List<Occurrence> arrivals;
  final Set<String> conflicts;
  bool _swap(List<Course> expected, List<Course> next) {
    final current = _source.courses;
    if (current.length != expected.length) return false;
    for (int i = 0; i < current.length; i++) {
      if (!identical(expected[i], current[i])) return false;
    }
    _source.courses = [...next];
    return true;
  }

  bool apply() => _swap(_before, _after);
  bool undo() => _swap(_after, _before);
}
