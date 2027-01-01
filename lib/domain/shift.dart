import 'dart:math' as math;
import 'routine.dart';
import 'schedule.dart';

class ShiftBlock {
  const ShiftBlock(this.first, this.last, this.events);
  final int first, last;
  final List<Occurrence> events;
  Set<String> get sources => events.map((e) => e.source).toSet();
}

/// An independent, read-only projection. Disjoint week numbers use the same
/// teaching week unless a reorganisation requires aligning calendar dates.
class ShiftWeek {
  ShiftWeek(this.reference, this.schedules, this.week) {
    // Deselecting the last source leaves an empty four-by-three grid.
    if (schedules.isEmpty) slots.fillRange(0, 3, 4);
    for (final schedule in schedules) {
      final counts = schedule.routine.counts;
      for (int i = 0; i < counts.length; i++) {
        slots[i] = math.max(slots[i], counts[i]);
      }
    }
    dates = List.generate(7, (i) => reference.dateOf(week, i + 1));
    final useDates =
        reference.rules.isNotEmpty || schedules.any((s) => s.rules.isNotEmpty);
    days = List.generate(7, (i) => _column(i, useDates));
    if (reference.smartWeekend) {
      while (days.length > 5 && days.last.isEmpty) {
        dates.removeLast();
        days.removeLast();
      }
    }
  }
  final Schedule reference;
  final List<Schedule> schedules;
  final int week;
  final slots = <int>[0, 0, 0];
  late final List<DateTime> dates;
  late final List<List<ShiftBlock>> days;
  int get count => slots[0] + slots[1] + slots[2];
  int index(int period, int relative) =>
      relative + (period > 0 ? slots[0] : 0) + (period > 1 ? slots[1] : 0);
  int period(int row) => row <= slots[0]
      ? 0
      : row <= slots[0] + slots[1]
      ? 1
      : 2;

  Map<int, Lesson> labels(DateTime date) => {
    for (final l in reference.lessonsOn(date))
      if (l.relative <= slots[l.period]) index(l.period, l.relative): l,
  };

  List<ShiftBlock> _column(int i, bool useDates) {
    final cells = List.generate(count, (_) => <Occurrence>[]);
    final outside = <Occurrence>[];
    for (final s in schedules) {
      final date = useDates ? dates[i] : s.dateOf(week, i + 1);
      final current = s.day(date);
      for (final e in current.entries()) {
        final c = e.course;
        if (c == null) continue;
        var included = false;
        for (final l in current.lessons) {
          if (c.custom != null
              ? e.span.intersects(l.span)
              : l.index >= c.first && l.index <= c.last) {
            cells[index(l.period, l.relative) - 1].add(e);
            included = true;
          }
        }
        if (!included) outside.add(e);
      }
    }
    final result = <ShiftBlock>[];
    for (int j = 0; j < count;) {
      final first = j + 1, events = cells[j];
      j++;
      while (j < count &&
          period(first) == period(j + 1) &&
          cells[j].length == events.length) {
        bool same = true;
        for (int k = 0; k < events.length; k++) {
          if (cells[j][k] != events[k]) {
            same = false;
            break;
          }
        }
        if (!same) break;
        j++;
      }
      if (events.isNotEmpty) result.add(ShiftBlock(first, j, events));
    }
    if (outside.isNotEmpty) {
      result.add(ShiftBlock(count + 1, count + 1, outside));
    }
    return result;
  }
}
