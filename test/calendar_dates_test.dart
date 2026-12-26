import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final monday = DateTime(2026, 3, 2);
  Schedule parse(
    String body, {
    DateTime? from,
    DateTime? through,
  }) => CalendarFormat.decode(
    'BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:example\nSUMMARY:Math\n$body\nEND:VEVENT\nEND:VCALENDAR',
    Schedule(start: monday),
    from: from,
    through: through,
  );

  test(
    'current and legacy calendars preserve locations, teachers and raw notes',
    () {
      const places = [
        ('A 101｜张 老师', 'A 101', '张 老师'),
        ('楼 A 101 | 吴老师', '楼 A 101', '吴老师'),
        ('｜张三', '', '张三'),
        ('东区 4 号楼｜', '东区 4 号楼', ''),
        ('Lecture Hall A', 'Lecture Hall A', ''),
      ];
      for (final (place, room, teacher) in places) {
        final s = parse(
          'DTSTART:20260302T080000\n'
          'LOCATION;ALTREP="https://example.org/venue?id=1":$place\n'
          r'DESCRIPTION:教师：李四\n带教材\,计算器',
        );
        final c = s.courses.single;
        expect((c.room, c.teacher), (room, teacher));
        expect(c.note, '教师：李四\n带教材,计算器');
        final output = CalendarFormat.encode(s, alarm: 5);
        expect(output, contains('LOCATION:$room｜$teacher\r\n'));
        final copy = CalendarFormat.decode(output, s).courses.single;
        expect((copy.room, copy.teacher, copy.note), (room, teacher, c.note));
      }
      final legacy = parse(
        'DTSTART:20260302T080000\nLOCATION:A 101 张三\n'
        'X-NEXIO-CLASSROOM:A 101\nX-NEXIO-TEACHER:张三',
      ).courses.single;
      expect((legacy.room, legacy.teacher), ('A 101', '张三'));
      final updated = parse(
        'DTSTART:20260302T080000\nLOCATION:实验楼｜周老师\n'
        'X-NEXIO-CLASSROOM:A 101\nX-NEXIO-TEACHER:张三',
      ).courses.single;
      expect((updated.room, updated.teacher), ('实验楼', '周老师'));
    },
  );

  test('Exchange and prefixed zone names preserve local clocks across DST', () {
    for (final zone in [
      '"China Standard Time"',
      '/freeassociation.sourceforge.net/Tzfile/Asia/Shanghai',
      '/Asia/Shanghai',
    ]) {
      final schedule = parse(
        'DTSTART;TZID=$zone:20260302T080000\nDURATION:PT40M',
      );
      final instant = DateTime.utc(2026, 3, 2);
      final localDate = instant.toLocal().date;
      expect(schedule.courses.single.day, localDate.weekday);
      expect(schedule.on(localDate).single.start.toUtc(), instant);
    }
    final schedule = parse(
      'DTSTART;TZID="Eastern Standard Time":20260302T100000\n'
      'RRULE:FREQ=WEEKLY;COUNT=2',
    );
    for (final time in [
      DateTime.utc(2026, 3, 2, 15),
      DateTime.utc(2026, 3, 9, 14),
    ]) {
      expect(schedule.on(time.toLocal().date).single.start.toUtc(), time);
    }
  });

  test('zoned weekdays are evaluated in the source zone across DST', () {
    const body = '''DTSTART;TZID=America/New_York:20260302T230000
DTEND;TZID=America/New_York:20260303T003000
RRULE:FREQ=WEEKLY;BYDAY=MO;COUNT=3''';
    final imported = parse(body);
    for (final instant in [
      DateTime.utc(2026, 3, 3, 4),
      DateTime.utc(2026, 3, 10, 3),
      DateTime.utc(2026, 3, 17, 3),
    ]) {
      final here = instant.toLocal();
      final course = imported.on(here.date).single;
      expect(course.start.toUtc(), instant);
      expect(course.span.duration, 90);
      final single = parse(body, from: here.date, through: here.date);
      expect(single.on(here.date).single.start.toUtc(), instant);
      expect(single.courses, hasLength(1));
    }
    expect(imported.on(DateTime.utc(2026, 3, 24, 3).toLocal().date), isEmpty);
  });
  test(
    'RDATE and EXDATE keep their own time zones and recurrence replacement is per instant',
    () {
      final schedule = parse('''DTSTART;TZID=America/New_York:20260302T230000
DURATION:PT50M
RRULE:FREQ=WEEKLY;BYDAY=MO;COUNT=3
EXDATE;TZID=UTC:20260310T030000
EXDATE:20260317T030000Z
RDATE:20260303T040000Z,20260303T060000Z
RDATE:20260303T060000Z,20260310T070000Z
END:VEVENT
BEGIN:VEVENT
UID:example
RECURRENCE-ID:20260303T040000Z
STATUS:CANCELLED''');
      final kept = [DateTime.utc(2026, 3, 3, 6), DateTime.utc(2026, 3, 10, 7)];
      final list = [
        for (int i = 0; i < 21; i++) ...schedule.on(monday.addDays(i)),
      ];
      expect(list.map((c) => c.start.toUtc()), kept);
      expect(list.map((c) => c.span.duration), [50, 50]);
    },
  );
  test('positive durations, overnight legacy exports and one-day boundary', () {
    Span slot(String after) =>
        parse('DTSTART:20260302T230000\n$after').on(monday).single.span;
    expect(slot('DURATION:PT1H30M').end, 1470);
    expect(slot('DURATION:PT3600S').end, 1440);
    expect(slot('DURATION:P1D').duration, 1440);
    expect(slot('DTEND:20260303T230000').duration, 1440);
    expect(slot('DTEND:20260302T003000').end, 1470);
    expect(slot('DTEND:20260302T230030').duration, 1);
    expect(slot('BEGIN:VALARM\nDURATION:PT1M\nEND:VALARM').duration, 60);
    expect(
      parse(
        'DTSTART;VALUE=DATE:20260302\nDTEND;VALUE=DATE:20260303',
      ).on(monday).single.span.start,
      480,
    );
  });
  test(
    'explicit spans longer than a day and inconsistent fields cannot shrink to short classes',
    () {
      for (final end in [
        'DURATION:PT25H',
        'DURATION:P2D',
        'DURATION:PT0S',
        'DURATION:-PT1H',
        'DURATION:PT',
        'DURATION:P',
        'DURATION:P1DT',
        'DURATION:PT999999999999999999S',
        'DTEND:20260303T130000',
        'DTEND:20260304T100000',
        'DTEND:20260301T130000',
        'DTEND:20260302T136100',
        'DTEND:20260302T130099',
        'DTEND:20260302',
        'DTEND:20260302T130000\nDURATION:PT1H',
      ]) {
        expect(
          () => parse('DTSTART:20260302T090000\n$end'),
          throwsFormatException,
          reason: end,
        );
      }
    },
  );
  test('folded lines, lower-case parameters, and UTF-8 round trip', () {
    final input = parse('''dtstart;tzid="Asia/Shanghai":20260302T100000
duration:PT5
 5M
description:教室一''');
    final t = DateTime.utc(2026, 3, 2, 2).toLocal();
    final entry = input.on(t.date).single;
    expect(entry.start, t);
    expect(entry.span.duration, 55);
    final copy = CalendarFormat.decode(
      CalendarFormat.encode(input),
      Schedule(start: monday),
    );
    expect(copy.on(t.date).single.note, '教室一');
  });
}
