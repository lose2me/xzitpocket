import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

String _file(
  String rules,
  String start, {
  String id = 'morning',
  String series = '',
}) =>
    '''BEGIN:VCALENDAR
BEGIN:VEVENT
UID:$id
SUMMARY:早课
DTSTART;TZID="/Private-Class-Zone":$start
DURATION:PT45M
$series
END:VEVENT
BEGIN:VTIMEZONE
TZID:Private-Class-Zone
$rules
END:VTIMEZONE
END:VCALENDAR''';

void main() {
  Iterable<DateTime> instants(String ics) {
    final s = CalendarFormat.decode(ics, Schedule(start: DateTime(2026, 1, 1)));
    final list = [
      for (final c in s.courses)
        for (final week in c.weeks)
          s.dateOf(week, c.day).at(c.range(s.routine.lessons())!.start).toUtc(),
    ]..sort();
    return list;
  }

  const fixed = '''BEGIN:STANDARD
DTSTART:19700101T000000
TZOFFSETTO:+0545
END:STANDARD''';
  test(
    'embedded definitions resolve after VEVENT and stay in their own calendar',
    () {
      final a = _file(fixed, '20260623T081500');
      final b = _file(
        fixed.replaceAll('+0545', '-03:30'),
        '20260623T081500',
        id: 'other',
      );
      expect(instants('$a\r\n$b'), [
        DateTime.utc(2026, 6, 23, 2, 30),
        DateTime.utc(2026, 6, 23, 11, 45),
      ]);
      expect(
        () => instants(_file('', '20260623T081500')),
        throwsFormatException,
      );
    },
  );
  const northern = '''BEGIN:DAYLIGHT
DTSTART:20070311T020000
TZOFFSETFROM:-0500
TZOFFSETTO:-0400
RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU
END:DAYLIGHT
BEGIN:STANDARD
DTSTART:20071104T020000
TZOFFSETFROM:-0400
TZOFFSETTO:-0500
RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU
END:STANDARD''';
  test(
    'recurrences, dates added and dates removed use the private zone at each instant',
    () {
      final data = _file(
        northern,
        '20260302T110000',
        series: '''RRULE:FREQ=WEEKLY;COUNT=3
EXDATE:20260309T110000
RDATE:20260317T110000''',
      );
      expect(instants(data), [
        DateTime.utc(2026, 3, 2, 16),
        DateTime.utc(2026, 3, 16, 15),
        DateTime.utc(2026, 3, 17, 15),
      ]);
    },
  );
  test('negative weekday ordinals and DST spanning the new year', () {
    const southern = '''BEGIN:STANDARD
DTSTART:20080406T030000
TZOFFSETFROM:+1100
TZOFFSETTO:+1000
RRULE:FREQ=YEARLY;BYMONTH=4;BYDAY=1SU
END:STANDARD
BEGIN:DAYLIGHT
DTSTART:20080928T020000
TZOFFSETFROM:+1000
TZOFFSETTO:+1100
RRULE:FREQ=YEARLY;BYMONTH=9;BYDAY=-1SU
END:DAYLIGHT''';
    final data = _file(
      southern,
      '20260921T140000',
      series: '''RRULE:FREQ=WEEKLY;COUNT=2
RDATE:20270101T140000''',
    );
    expect(instants(data), [
      DateTime.utc(2026, 9, 21, 4),
      DateTime.utc(2026, 9, 28, 3),
      DateTime.utc(2027, 1, 1, 3),
    ]);
  });
  test('embedded data cannot override known IANA zones', () {
    final data = _file(fixed, '20260105T081500')
        .replaceAll('/Private-Class-Zone', 'Asia/Shanghai')
        .replaceAll('Private-Class-Zone', 'Asia/Shanghai');
    expect(instants(data), [DateTime.utc(2026, 1, 5, 0, 15)]);
  });
}
