import 'routine.dart';
import 'schedule.dart';
import 'values.dart';

/// One countdown interval. A positive section number is a class, zero is
/// the break between two classes, and null denotes the original whole event.
class Countdown {
  const Countdown(this.span, [this.section]);

  final Span span;
  final int? section;
  bool get isBreak => section == 0;

  static Iterable<Countdown> intervals(
    Occurrence event,
    Routine routine, {
    required bool perSection,
  }) sync* {
    final course = event.course;
    if (!perSection ||
        course == null ||
        course.custom != null ||
        course.first == course.last) {
      yield Countdown(event.span);
      return;
    }
    final lessons = routine.lessons(event.date, course.day);
    if (course.first < 1 ||
        course.last > lessons.length ||
        course.first > course.last) {
      yield Countdown(event.span);
      return;
    }
    for (int i = course.first - 1; i < course.last; i++) {
      final lesson = lessons[i];
      yield Countdown(lesson.span, lesson.index);
      if (i + 1 < course.last) {
        final until = lessons[i + 1].span.start;
        if (until > lesson.span.end) {
          yield Countdown(Span(lesson.span.end, until), 0);
        }
      }
    }
  }

  static Countdown? active(
    Occurrence event,
    Routine routine,
    DateTime now, {
    required bool perSection,
  }) {
    if (event.start.isAfter(now) || !event.end.isAfter(now)) return null;
    return intervals(event, routine, perSection: perSection).firstWhere(
      (interval) => event.date.at(interval.span.end).isAfter(now),
      orElse: () => Countdown(event.span),
    );
  }
}
