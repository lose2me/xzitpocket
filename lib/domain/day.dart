import 'lanes.dart';
import 'schedule.dart';
import 'values.dart';

/// Keeps a lesson crossing midnight as one editable record. A day's timeline
/// shows only the visible part, while the editor receives the original span.
class DayPlan {
  DayPlan({
    required this.timetable,
    required this.now,
    required List<Occurrence> today,
    required List<Occurrence> yesterday,
  }) : events = [
         ...yesterday.where((e) => e.end.isAfter(timetable.date)),
         ...today,
       ] {
    events.sort((a, b) {
      final day = a.date.compareTo(b.date);
      if (day != 0) return day;
      final start = a.span.start.compareTo(b.span.start);
      if (start != 0) return start;
      final end = a.span.end.compareTo(b.span.end);
      return end != 0 ? end : a.id.compareTo(b.id);
    });
    final lessons = timetable.lessons;
    afternoon =
        lessons.where((e) => e.period == 1).firstOrNull?.span.start ?? 720;
    evening =
        lessons.where((e) => e.period == 2).firstOrNull?.span.start ?? 1110;
    for (final item in events) {
      final i = item.date != date
          ? 0
          : item.span.start < afternoon
          ? 1
          : item.span.start < evening
          ? 2
          : 3;
      groups[i].add(item);
    }
  }
  final TeachingDay timetable;
  final DateTime now;
  DateTime get date => timetable.date;
  Schedule get schedule => timetable.schedule;
  final List<Occurrence> events;
  final groups = List.generate(4, (_) => <Occurrence>[]);
  late final int afternoon, evening;
  bool get current => date == now.date;

  // The assistant counts lessons. Exams can also appear in its carousel,
  // while ordinary events belong only to the list and timeline.
  late final int exams = events.where((e) => e.agenda?.exam == true).length;
  late final DayPlan lessons = events.every((e) => e.agenda == null)
      ? this
      : DayPlan(
          timetable: timetable,
          now: now,
          today: events.where((e) => e.agenda == null).toList(),
          yesterday: const [],
        );
  late final List<Occurrence> assistant = _assistant();

  List<Occurrence> _assistant() {
    bool eligible(Occurrence e) => e.agenda?.exam != false;
    final ongoing = active.where(eligible).toList();
    if (ongoing.isNotEmpty) return ongoing;
    return events
        .where((e) => eligible(e) && e.start.isAfter(now))
        .take(1)
        .toList();
  }

  /// For an opened date, prefer an event that starts on that date. A
  /// carry-over is drawn at midnight, not at yesterday's clock time.
  int get firstVisibleStart =>
      events.where((item) => item.date == date).firstOrNull?.span.start ??
      (events.isEmpty ? 480 : 0);

  Holiday? get holiday => timetable.holiday;
  Holiday? get nextHoliday {
    if (!schedule.options.flag('holidays', true)) return null;
    final list =
        schedule.holidays
            .where(
              (h) =>
                  !h.workday &&
                  h.start.isAfter(date) &&
                  h.start.daysFrom(date) <= 30 &&
                  schedule.holidayOn(h.start)?.workday == false,
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    return list.firstOrNull;
  }

  late final List<Occurrence> active =
      events.where((e) => !e.start.isAfter(now) && e.end.isAfter(now)).toList()
        ..sort((a, b) => a.end.compareTo(b.end));

  /// Only lessons form conflicts in the list. An interleaved agenda item
  /// keeps its own card and must not connect two unrelated classes.
  late final sections = _sections();
  List<List<List<Occurrence>>> _sections() {
    final result = List.generate(4, (_) => <List<Occurrence>>[]);
    DateTime? end;
    late List<Occurrence> chain;
    for (int i = 0; i < groups.length; i++) {
      for (final item in groups[i]) {
        if (item.agenda != null) {
          result[i].add([item]);
          continue;
        }
        if (end == null || !item.start.isBefore(end)) {
          result[i].add(chain = [item]);
          end = item.end;
        } else {
          chain.add(item);
          if (item.end.isAfter(end)) end = item.end;
        }
      }
    }
    return result;
  }

  Occurrence? get next => events.where((e) => e.start.isAfter(now)).firstOrNull;
  int get remaining => events.where((e) => e.end.isAfter(now)).length;

  /// CMP fires only on the transition out of the final class while the
  /// assistant is visible. A refresh, editing a meeting or reopening a
  /// timetable after class must never replay the celebration.
  bool lastClassJustEnded(DayPlan previous) {
    if (!current ||
        !previous.current ||
        previous.date != date ||
        previous.schedule != schedule ||
        !now.isAfter(previous.now) ||
        previous.assistant.isEmpty ||
        assistant.isNotEmpty) {
      return false;
    }
    final last = previous.assistant.last;
    final since = now.difference(last.end);
    return !last.start.isAfter(previous.now) &&
        !since.isNegative &&
        since <= const Duration(milliseconds: 2500) &&
        events.any(
          (e) => e.id == last.id && e.start == last.start && e.end == last.end,
        );
  }

  static Span newAgendaSpan(DateTime day, DateTime now, Schedule schedule) {
    final minutes = day == now.date
        ? ((now.hour * 60 + now.minute + 29) ~/ 30 * 30).clamp(0, 1410)
        : schedule.lessonsOn(day).firstOrNull?.span.start ?? 540;
    return Span(minutes, minutes + 60);
  }

  List<Lane<Occurrence>> columns({int minimumMinutes = 0}) => partition([
    for (final e in events)
      (
        item: e,
        start: e.date == date ? e.span.start : 0,
        end: (e.date == date ? e.span.end : e.span.end - 1440).clamp(1, 1440),
      ),
  ], minimum: minimumMinutes);
}
