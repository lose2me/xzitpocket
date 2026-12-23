import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/day.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final date = DateTime(2026, 12, 21);
  final schedule = Schedule(start: date);
  Occurrence make(int a, int b, {bool previous = false}) => Occurrence(
    date: previous ? date.addDays(-1) : date,
    span: Span(a, b),
    week: 1,
    title: '$a',
  );
  DayPlan plan(
    List<Occurrence> events, {
    List<Occurrence> previous = const [],
    int minute = 15,
  }) => DayPlan(
    date: date,
    now: date.at(minute),
    schedule: schedule,
    today: events,
    yesterday: previous,
  );
  test(
    'a carry-over alone focuses midnight, with a later lesson focus that lesson',
    () {
      final night = make(1350, 1490, previous: true);
      expect(plan([], previous: [night]).firstVisibleStart, 0);
      expect(plan([make(460, 510)], previous: [night]).firstVisibleStart, 460);
      expect(plan([]).firstVisibleStart, 480);
    },
  );
  test(
    'midnight carry is clipped once without changing the source for editing',
    () {
      final overlap = make(1380, 1480, previous: true);
      final morning = make(20, 70);
      final p = plan(
        [morning, make(840, 910), make(1110, 1200)],
        previous: [make(1360, 1440, previous: true), overlap],
      );
      expect(p.events.length, 4);
      expect(p.groups.map((g) => g.length), [1, 1, 1, 1]);
      expect(p.active, [overlap]);
      expect(p.next, morning);
      expect(p.remaining, 4);
      final rows = p.columns();
      expect(rows.first.start, 0);
      expect(rows.first.end, 40);
      expect(rows.first.item.span.start, 1380);
      expect(rows.map((r) => r.count), [2, 2, 1, 1]);
    },
  );
  test(
    'half-open edges and chained overlaps release lanes for later items',
    () {
      final p = plan([
        make(0, 15),
        make(15, 45),
        make(20, 70),
        make(50, 80),
        make(80, 90),
      ], minute: 15);
      expect(p.active.single.span.start, 15);
      expect(p.remaining, 4);
      final rows = p.columns();
      expect(rows.map((r) => r.count), [1, 2, 2, 2, 1]);
      expect(rows.map((r) => r.index), [0, 0, 1, 0, 0]);
      expect(p.columns(minimumMinutes: 32).map((r) => r.count), [
        3,
        3,
        3,
        3,
        3,
      ]);
    },
  );
  test(
    'new appointment snaps to half hour, follows the first lesson on other days',
    () {
      for (final (before, after) in [
        (1, 30),
        (60, 60),
        (674, 690),
        (1438, 1410),
      ]) {
        final span = DayPlan.newAgendaSpan(date, date.at(before), schedule);
        expect(span.start, after);
        expect(span.duration, 60);
      }
      expect(DayPlan.newAgendaSpan(date, date.addDays(1), schedule).start, 480);
    },
  );
  test('holiday countdown honors a make-up day and disabled holidays', () {
    final s = Schedule(
      start: date,
      holidays: [
        Holiday(date.addDays(5), date.addDays(5), 'A'),
        Holiday(date.addDays(5), date.addDays(5), 'B', follow: date),
        Holiday(date.addDays(8), date.addDays(9), 'C'),
      ],
    );
    final p = DayPlan(
      date: date,
      now: date,
      schedule: s,
      today: [],
      yesterday: [],
    );
    expect(p.nextHoliday?.name, 'C');
    s.options['holidays'] = false;
    expect(p.nextHoliday, isNull);
  });
}
