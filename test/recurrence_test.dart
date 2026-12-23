import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/recurrence.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/domain/schedule.dart';

void main() {
  test(
    'one-off agendas and exams match a civil date regardless of the time',
    () {
      final date = DateTime(2024, 2, 29, 13, 45);
      for (final entry in [
        Agenda(title: '活动', date: date, span: const Span(825, 875)),
        Agenda(
          title: '考试',
          date: date,
          span: const Span(825, 875),
          seat: '',
          repeat: const {'unit': 1},
        ),
      ]) {
        for (final day in [
          date.date,
          date.at(1439),
          DateTime.utc(2024, 2, 29, 23),
          date.addDays(1),
          date.addDays(-1),
          DateTime(2024, 3, 29),
          DateTime(2028, 2, 29),
        ]) {
          expect(
            entry.occursOn(day),
            day.month == 2 && day.day == 29 && day.year == 2024,
          );
          expect(entry.pattern.matches(day), entry.occursOn(day));
        }
      }
    },
  );
  test(
    'fast-forward count agrees with day-by-day recurrence for partial weeks',
    () {
      final first = DateTime(2024, 2, 29);
      for (final weekStart in [1, 3, 7]) {
        for (final weekly in [true, false]) {
          for (final interval in [1, 2, 4, 7, 19, 147, 2147483647]) {
            for (final weekdays in [
              <int>[],
              [1, 2, 5, 7],
              [4],
              [6, 6],
            ]) {
              final rule = RepeatDays(
                first: first,
                interval: interval,
                weekly: weekly,
                weekStart: weekStart,
                weekdays: weekdays,
              );
              var seen = 0;
              for (int n = 0; n < 1096; n++) {
                final d = first.addDays(n);
                if (n < 10 || n % 31 == 0 || n == 1095) {
                  expect(
                    rule.before(d),
                    seen,
                    reason: '$weekly $weekStart $interval $weekdays $n',
                  );
                }
                if (rule.matches(d)) seen++;
              }
            }
          }
        }
      }
    },
  );

  test(
    'year boundary, leap days, ordinal weekdays and duplicate month ends',
    () {
      void expectDates(String from, Json repeat, List<String> expected) {
        final a = Agenda(
          title: 'test',
          date: parseDate(from)!,
          span: const Span(0, 1),
          repeat: {...repeat, 'count': expected.length},
        );
        final actual = <String>[];
        for (int i = 0; i < 3700; i++) {
          final d = a.date.addDays(i);
          if (a.occursOn(d)) actual.add(d.iso);
        }
        expect(actual, expected);
      }

      expectDates(
        '2024-02-29',
        {'unit': 5},
        ['2024-02-29', '2028-02-29', '2032-02-29'],
      );
      expectDates(
        '2025-10-09',
        {
          'unit': 5,
          'months': [12, 1, 2],
        },
        ['2025-12-09', '2026-01-09', '2026-02-09'],
      );
      expectDates(
        '2025-01-31',
        {
          'unit': 3,
          'monthDays': [31, -1],
        },
        ['2025-01-31', '2025-02-28', '2025-03-31'],
      );
      expectDates(
        '2025-01-31',
        {'unit': 3},
        ['2025-01-31', '2025-03-31', '2025-05-31'],
      );
      expectDates(
        '2024-02-10',
        {
          'unit': 4,
          'days': [4],
          'ordinal': -1,
        },
        ['2024-02-29', '2024-03-28', '2024-04-25'],
      );
      expectDates(
        '2024-02-10',
        {
          'unit': 4,
          'days': [4],
          'ordinal': 5,
        },
        ['2024-02-29', '2024-05-30', '2024-08-29'],
      );
    },
  );

  test('week-start, time-based UNTIL and duration boundaries survive ICS', () {
    final start = DateTime(2026, 12, 21);
    Schedule series(String rule) => CalendarFormat.decode('''BEGIN:VCALENDAR
BEGIN:VEVENT
SUMMARY:Check
DTSTART:20261226T080000
DTEND:20261226T090000
RRULE:$rule
END:VEVENT
END:VCALENDAR''', Schedule(start: start));
    final sunday = series('FREQ=WEEKLY;INTERVAL=2;BYDAY=SA,SU;WKST=SU;COUNT=3');
    expect(sunday.on(DateTime(2026, 12, 27)), isEmpty);
    expect(sunday.on(DateTime(2027, 1, 3)), hasLength(1));
    expect(sunday.on(DateTime(2027, 1, 9)), hasLength(1));
    expect(sunday.on(DateTime(2027, 1, 17)), isEmpty);
    final early = series('FREQ=DAILY;UNTIL=20261227T074500');
    expect(early.courses, hasLength(1));
    final day = series('FREQ=DAILY;UNTIL=20261227');
    expect(day.courses, hasLength(2));
    expect(
      () => series('FREQ=DAILY;INTERVAL=9999999999999'),
      throwsFormatException,
    );
    expect(() => series('FREQ=WEEKLY;WKST=X'), throwsFormatException);
  });
}
