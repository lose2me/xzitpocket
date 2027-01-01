import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

String _file(List<String> events) => [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  for (final event in events) ...['BEGIN:VEVENT', event, 'END:VEVENT'],
  'END:VCALENDAR',
].join('\r\n');

void main() {
  final monday = DateTime(2026, 12, 21);
  CalendarImport read(
    List<String> events, {
    bool derive = false,
    Routine? routine,
  }) => CalendarFormat.plan(
    _file(events),
    Schedule(start: monday, routine: routine),
    from: monday,
    through: monday.addDays(55),
    source: CalendarSource.calDav,
    deriveTerm: derive,
  );
  const first = '''UID:class
SUMMARY:高等数学
LOCATION:A101｜张老师
DESCRIPTION:带教材
DTSTART:20261221T080000
DTEND:20261221T084500''';
  const master = '''$first
RRULE:FREQ=WEEKLY;COUNT=4
BEGIN:VALARM
DESCRIPTION:提醒
DURATION:PT5M
END:VALARM''';
  const moved = '''UID:class
RECURRENCE-ID:20261228T080000
DTSTART:20261229T110000''';
  const cancelled = '''UID:class
RECURRENCE-ID:20270104T080000
STATUS:CANCELLED''';

  test(
    'an exception before or after its master inherits only missing fields',
    () {
      for (final events in [
        [master, moved, cancelled],
        [moved, cancelled, master],
      ]) {
        final preview = read(events);
        expect(preview.occurrences, 3);
        expect(preview.cancelled, 1);
        final s = preview.schedule;
        expect(s.courses, hasLength(2));
        final c = s.courses.first;
        expect(c.id, 'cdav_a50877adf4360bfc');
        expect(c.weeks, {1, 4});
        expect(s.on(monday.addDays(7)), isEmpty);
        final shifted = s.on(monday.addDays(8)).single;
        expect(shifted.start, DateTime(2026, 12, 29, 11));
        expect(shifted.span.duration, 45);
        expect(
          (shifted.title, shifted.room, shifted.teacher, shifted.note),
          ('高等数学', 'A101', '张老师', '带教材'),
        );
        expect(s.on(monday.addDays(14)), isEmpty);
      }
    },
  );
  test(
    'newer revisions win, including date-only cancellation and new duration',
    () {
      final p = read([
        master,
        '$first\nSUMMARY:旧课\nSEQUENCE:0',
        '$master\nSEQUENCE:3',
        moved,
        '$moved\nSEQUENCE:2\nDURATION:PT2H\nLOCATION:实验楼 | 李老师\nDESCRIPTION:新备注',
        'UID:class\nRECURRENCE-ID;VALUE=DATE:20270104\nSTATUS:CANCELLED',
      ]);
      expect(p.occurrences, 3);
      final e = p.schedule.on(monday.addDays(8)).single;
      expect(
        (e.span.duration, e.room, e.teacher, e.note),
        (120, '实验楼', '李老师', '新备注'),
      );
      expect(p.schedule.courses.first.weeks, {1, 4});
    },
  );
  test('source timezone is used for an unqualified recurrence ID', () {
    final preview = read([
      '''UID:zone
DTSTART;TZID=America/New_York:20261222T110000
DURATION:PT90M
RRULE:FREQ=WEEKLY;COUNT=2
SUMMARY:外语''',
      '''UID:zone
RECURRENCE-ID:20261229T110000
STATUS:CANCELLED''',
    ]);
    expect(preview.occurrences, 1);
    final t = DateTime.utc(2026, 12, 22, 16);
    expect(preview.schedule.on(t.toLocal().date).single.start.toUtc(), t);
  });
  test(
    'CalDAV separates independent series while a local file groups them',
    () {
      final next = first
          .replaceFirst('UID:class', 'UID:b')
          .replaceAll('20261221', '20261228');
      final current = read([first, next]).schedule;
      expect(current.courses.map((c) => c.id).toSet(), hasLength(2));
      expect(
        current.courses.map((c) => c.id),
        read([next, first]).schedule.courses.map((c) => c.id),
      );
      final local = CalendarFormat.decode(
        _file([first, next]),
        Schedule(start: monday),
      );
      expect(local.courses.single.weeks, {1, 2});
      expect(local.courses.single.id, isNot(startsWith('cdav_')));
    },
  );
  test('derive an empty term from the first and last usable events only', () {
    final p = read([
      '''SUMMARY:节日
DTSTART;VALUE=DATE:20261221''',
      cancelled,
      moved,
      first.replaceAll('20261221', '20270111'),
      'SUMMARY:无效\nDTSTART:20261299T110000',
      'SUMMARY:不支持\nDTSTART:20261224T110000\nRRULE:FREQ=MONTHLY',
    ], derive: true);
    expect((p.allDay, p.cancelled, p.invalid, p.unsupported), (1, 1, 1, 1));
    expect(p.incomplete, isTrue);
    expect(
      (p.schedule.start, p.schedule.weeks, p.occurrences),
      (monday.addDays(7), 3, 2),
    );
    expect(p.schedule.courses.first.weeks, {1});
    expect(p.schedule.courses.last.weeks, {3});
  });
  test(
    'a partial minute cannot silently snap to a section, nor alter the clock via private properties',
    () {
      final c = read([
        '''${first.replaceFirst('T080000', 'T080030')}
X-NEXIO-CUSTOM-START:12:10
X-NEXIO-CUSTOM-END:13:10''',
      ]).schedule.courses.single;
      expect(c.custom.toString(), '08:00-08:45');
      expect(c.id, 'cdav_a52494e121f24c9d');
      final r = read([
        first.replaceFirst('A101｜张老师', 'A101 张老师'),
      ]).schedule.courses.single;
      expect((r.room, r.teacher), ('', ''));
    },
  );
  test(
    'seasonal routines share section numbers, not necessarily the clock',
    () {
      final routine = Routine({
        'routines': [
          {
            'effectiveMonth': 1,
            'effectiveDay': 1,
            'morningStartHour': 7,
            'morningStartMinute': 5,
          },
          {'effectiveMonth': 12, 'effectiveDay': 1, 'morningStartHour': 8},
        ],
      });
      final s = read([master], routine: routine).schedule;
      expect(s.courses.map((c) => c.first), [1, 2]);
      expect(s.courses.first.weeks, {1, 2});
      expect(s.courses.last.weeks, {3, 4});
      final restored = Schedule.fromJson(s.toJson());
      final shared = ShareFormat.decode(
        ShareFormat.encode(s, at: monday),
        Schedule(),
      );
      for (final schedule in [s, restored, shared]) {
        for (var i = 0; i < 4; i++) {
          expect(
            schedule.on(monday.addDays(7 * i)).single.span.toString(),
            '08:00-08:45',
          );
        }
      }
    },
  );
  test(
    '100 teaching weeks still fit when two calendar weeks form one week',
    () {
      final term = Schedule(
        start: monday,
        weeks: 100,
        rules: [const WeekRule(1, 2, 3)],
      );
      final end = term.dateOf(100, 7);
      final preview = CalendarFormat.plan(
        _file(['$first\nRRULE:FREQ=WEEKLY;COUNT=101']),
        term,
        from: monday,
        through: end,
      );
      expect(preview.occurrences, 100);
      expect(preview.schedule.weeks, 100);
      expect(preview.schedule.courses.single.weeks, contains(100));
      expect(preview.schedule.on(end.addDays(-6)).single.title, '高等数学');
    },
  );
  test(
    'no usable meeting or excessive range never produces an empty replacement',
    () {
      expect(() => read([cancelled]), throwsFormatException);
      expect(
        () => read([master.replaceAll('20261221', '20281221')]),
        throwsFormatException,
      );
      expect(
        () => CalendarFormat.plan(
          _file([master]),
          Schedule(),
          from: monday,
          through: monday.addDays(700),
        ),
        throwsFormatException,
      );
    },
  );
}
