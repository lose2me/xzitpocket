import 'agenda.dart';
import 'values.dart';

enum ExamStatus { ongoing, upcoming, ended }

/// Exams follow calendar terms even when a timetable has been shifted.
/// January belongs to the autumn term of the preceding calendar year.
typedef ExamTerm = ({int year, int semester});

ExamTerm examTerm(DateTime date) => (
  year: date.month < 8 ? date.year - 1 : date.year,
  semester: date.month >= 2 && date.month <= 7 ? 2 : 1,
);

class ExamSlot {
  ExamSlot(this.item, DateTime now)
    : term = examTerm(item.date),
      start = item.date.at(item.span.start),
      status = !now.isBefore(item.date.at(item.span.end))
          ? ExamStatus.ended
          : now.isBefore(item.date.at(item.span.start))
          ? ExamStatus.upcoming
          : ExamStatus.ongoing;

  final Agenda item;
  final DateTime start;
  final ExamTerm term;
  final ExamStatus status;

  static List<ExamSlot> schedule(Iterable<Agenda> items, DateTime now) {
    final current = examTerm(now);
    int order(ExamTerm term) =>
        2 * (term.year - current.year) + term.semester - current.semester;
    final exams = [
      for (final item in items)
        if (item.exam) ExamSlot(item, now),
    ];
    return exams..sort((a, b) {
      final x = order(a.term), y = order(b.term);
      if (x.isNegative != y.isNegative) return x.isNegative ? 1 : -1;
      if (x != y) return x.abs().compareTo(y.abs());
      if (a.status != b.status) return a.status.index.compareTo(b.status.index);
      return a.status == ExamStatus.ended
          ? b.start.compareTo(a.start)
          : a.start.compareTo(b.start);
    });
  }
}
