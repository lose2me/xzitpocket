import 'routine.dart';
import 'schedule.dart';
import 'values.dart';

/// A zero end follows the last period when the user changes timetables.
/// The interval checks the start of the class, including custom clock times.
class ReminderSections {
  const ReminderSections._(this.count, this.first, this.last);
  factory ReminderSections(Json settings, int count) {
    final total = count < 1 ? 1 : count;
    final first = settings.integer('beforeFirst', 1).clamp(1, total);
    final last = settings.integer('beforeLast');
    return ReminderSections._(
      total,
      first,
      last <= 0 ? 0 : last.clamp(first, total),
    );
  }

  final int first, last, count;
  bool get limited => first > 1 || last > 0;

  bool includes(Occurrence event, List<Lesson> lessons) {
    if (!limited) return true;
    if (first <= lessons.length && last <= lessons.length) {
      final from = lessons[first - 1].span.start;
      final until = last == 0 ? null : lessons[last - 1].span.end;
      if (until == null || until >= from) {
        return event.span.start >= from &&
            (until == null || event.span.start <= until);
      }
    }
    final course = event.course;
    return course == null ||
        course.custom != null ||
        course.first >= first && (last == 0 || course.first <= last);
  }
}

/// Keep the last minute selection while switching to whole-class progress.
/// Existing installations stored only "period", with zero meaning full time.
class InClassTiming {
  const InClassTiming(this.beforeEnd, this.minutes);
  factory InClassTiming.read(Json settings) {
    final saved = settings.integer('period').clamp(0, 180);
    return InClassTiming(
      settings.flag('beforeEnd', saved > 0),
      saved == 0 && !settings.containsKey('beforeEnd') ? 10 : saved,
    );
  }
  final bool beforeEnd;
  final int minutes;
  bool get atEnd => beforeEnd && minutes == 0;
  Json get settings => {'beforeEnd': beforeEnd, 'period': minutes};
}
