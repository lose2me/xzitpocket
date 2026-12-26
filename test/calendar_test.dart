import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/caldav.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/data/calendar_export.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/ui/import_courses.dart';
import 'package:xzitpocket/ui/kit.dart' show CheckboxListTile, Size;
import 'support.dart';

class _Server extends Network {
  final String raw;
  _Server(this.raw);
  int calls = 0;
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    calls++;
    expect(method, 'REPORT');
    expect(url.toString(), 'https://dav.example/classes/');
    expect(headers['Depth'], '1');
    expect(headers['Authorization'], startsWith('Basic '));
    expect(body, contains('<c:time-range'));
    expect(body, contains('name="VEVENT"'));
    expect(body, isNot(contains('password')));
    return raw;
  }
}

String response(String data) =>
    '''<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
<d:response><d:href>https://other.example/ignored</d:href>
  <d:propstat><d:prop><c:calendar-data><![CDATA[BEGIN:VCALENDAR
VERSION:2.0
$data
END:VCALENDAR]]></c:calendar-data></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat>
  <d:propstat><d:prop><c:calendar-data>BEGIN:VCALENDAR
BEGIN:VEVENT
DTSTART:20261222T080000
SUMMARY:ignored
END:VEVENT
END:VCALENDAR</c:calendar-data></d:prop><d:status>HTTP/1.1 404 Not Found</d:status></d:propstat>
</d:response></d:multistatus>''';

void main() {
  final start = monday.date;
  final last = start.addDays(27);
  test(
    'CalDAV uses one read-only request with a bounded range and no href replay (#132)',
    () async {
      final server = _Server(
        response('''BEGIN:VEVENT
UID:allday
DTSTART;VALUE=DATE:20261228
DTEND;VALUE=DATE:20261229
SUMMARY:全天活动
END:VEVENT
BEGIN:VEVENT
UID:series
DTSTART:20261207T080000
DTEND:20261207T084500
SUMMARY:早课
LOCATION:A 101｜陈老师
DESCRIPTION:请带教材
RRULE:FREQ=WEEKLY;COUNT=6
END:VEVENT
BEGIN:VEVENT
UID:series
RECURRENCE-ID:20261228T080000
DTSTART:20261229T100000
DTEND:20261229T110000
SUMMARY:补课
END:VEVENT
BEGIN:VEVENT
UID:series
RECURRENCE-ID:20270104T080000
STATUS:CANCELLED
END:VEVENT
BEGIN:VEVENT
DTSTART:20270124T100000
SUMMARY:outside
END:VEVENT'''),
      );
      final dav = CalDav(
        'https://dav.example/classes/',
        'student',
        'password',
        client: server,
      );
      final raw = await dav.read(start, last);
      final schedule = CalDav.parse((raw, Schedule(), start, last));
      expect(server.calls, 1);
      expect(schedule.start, start);
      expect(schedule.weeks, 4);
      expect(schedule.courses.map((e) => e.title), ['早课', '补课']);
      expect(schedule.courses.first.weeks, {1, 4});
      expect(schedule.courses.first.room, 'A 101');
      expect(schedule.courses.first.teacher, '陈老师');
      expect(schedule.courses.first.note, '请带教材');
      expect(schedule.courses.last.day, 2);
      expect(schedule.courses.last.weeks, {2});
      await expectLater(dav.read(last, start), throwsFormatException);
      await expectLater(
        dav.read(start, start.addDays(700)),
        throwsFormatException,
      );
      expect(server.calls, 1);
    },
  );
  test(
    'remote calendar XML rejects DTDs, missing calendar data and plain HTTP',
    () {
      for (final url in [
        'http://calendar.example',
        'https://foo@user.example',
        'https://example.com/?pass=x',
      ]) {
        expect(() => CalDav(url, 'user', 'pw'), throwsFormatException);
      }
      for (final data in [
        '<!DOCTYPE bad><multistatus/>',
        '<broken',
        '<html/>',
        response(''),
      ]) {
        expect(
          () => CalDav.parse((data, Schedule(), start, last)),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'native and ICS expand the same swap, skipped holiday, note policy and midnight spans',
    () {
      final s = Schedule(
        start: start,
        weeks: 3,
        courses: [
          Course(
            name: '夜课',
            day: 1,
            weeks: [1, 2, 3],
            note: '私人',
            custom: const Span(1380, 1470),
          ),
        ],
        holidays: [
          Holiday(start, start, '假日'),
          Holiday(start.addDays(3), start.addDays(3), '补课', follow: start),
        ],
      );
      final native = object(jsonDecode(CalendarEvent.native((s, 10))));
      final ics = CalendarFormat.encode(s, alarm: 10).replaceAll('\r\n ', '');
      expect(native['alarm'], 10);
      expect(native['events'], hasLength(3));
      expect(jsonEncode(native), isNot(contains('私人')));
      expect(ics, contains('私人'));
      for (final e in objects(native['events'])) {
        expect(ics, contains('UID:${e.str('uid')}'));
        expect(
          e.integer('end') - e.integer('begin'),
          const Duration(minutes: 90).inMilliseconds,
        );
      }
      expect(ics, contains('DTSTART:20261224T230000'));
      expect(ics, isNot(contains('DTSTART:20261221T230000')));
      expect(
        () => CalendarEvent.native((Schedule(), null)),
        throwsFormatException,
      );
    },
  );
  testWidgets(
    'import review can exclude an item and preserve earlier choices',
    (t) async {
      setup(t, const Size(360, 720));
      final m = fixture();
      final list = m.schedule.courses;
      await show(t, m, ImportCourses(list, selected: [list.first, list.last]));
      expect(find.text('确定 (2)'), findsOneWidget);
      await t.tap(find.byType(CheckboxListTile).last);
      await t.pumpAndSettle();
      expect(find.text('确定 (1)'), findsOneWidget);
      expect(m.schedule.courses, hasLength(3));
      await close(t);
      m.dispose();
    },
  );
}
