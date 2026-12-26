import 'agenda.dart';
import 'schedule.dart';
import 'values.dart';

/// A week without lessons in the middle of a term is still a teaching week.
/// Only the outer boundaries of actual lessons and agenda entries matter.
class TeachingSpan {
  const TeachingSpan._(this.first, this.last);
  final int first, last;

  bool onBreak(int week) =>
      last > 0 && week > 0 && (week < first || week > last);

  factory TeachingSpan(Schedule term, Iterable<Agenda> agenda) {
    var first = term.weeks + 1, last = 0;
    void include(int week) {
      if (week < 1 || week > term.weeks) return;
      if (week < first) first = week;
      if (week > last) last = week;
    }

    for (final course in term.courses) {
      for (final week in course.weeks) {
        include(week);
      }
      if (first == 1 && last == term.weeks) break;
    }

    final end = term.start.addDays(7 * term.weeks - 1);
    for (final event in agenda) {
      if (first == 1 && last == term.weeks) break;
      if (event.repeat.isEmpty || event.exam) {
        include(term.weekAt(event.date));
        continue;
      }
      // Skip years of a recurring event's history. Check only the edges that
      // can extend the current teaching span, within this term.
      final start = event.date.isAfter(term.start) ? event.date : term.start;
      for (
        var d = start;
        !d.isAfter(end) && term.weekAt(d) < first;
        d = d.addDays(1)
      ) {
        if (event.occursOn(d)) {
          include(term.weekAt(d));
          break;
        }
      }
      for (
        var d = end;
        !d.isBefore(start) && term.weekAt(d) > last;
        d = d.addDays(-1)
      ) {
        if (event.occursOn(d)) {
          include(term.weekAt(d));
          break;
        }
      }
    }
    return TeachingSpan._(first, last);
  }
}
