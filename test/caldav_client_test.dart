import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/caldav.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

class _Server extends Network {
  _Server(this.responses);
  final List<Object> responses;
  final requests = <(String, String, String)>[];
  final bodies = <String>[];
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expect(url.origin, 'https://dav.example');
    expect(url.userInfo, isEmpty);
    expect(
      headers['Authorization'],
      'Basic ${base64Encode(utf8.encode('我:pa:ss'))}',
    );
    expect(body, isNot(contains('pa:ss')));
    expect(['PROPFIND', 'REPORT'], contains(method));
    requests.add((method, url.path, headers['Depth']!));
    bodies.add(body!);
    final response = responses.removeAt(0);
    if (response is Exception) throw response;
    return response as String;
  }

  CalDav get client => CalDav('dav.example', '我', 'pa:ss', client: this);
}

String _xml(String data) =>
    '''<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:i="http://apple.com/ns/ical/">
$data</d:multistatus>''';
String _item(String fields, {String href = '', int code = 200}) =>
    '''<d:response>
<d:href>$href</d:href><d:propstat><d:prop>$fields</d:prop>
<d:status>HTTP/1.1 $code HTTP</d:status></d:propstat></d:response>''';
const _calendar =
    '<d:resourcetype><d:collection/><c:calendar/></d:resourcetype>';
const _name = '<d:displayname>春季 &amp; 实验课</d:displayname>';
const _entry = '''<c:calendar-data><![CDATA[BEGIN:VCALENDAR
BEGIN:VEVENT
DTSTART:20261221T090000
DURATION:PT30M
SUMMARY:实验
END:VEVENT
BEGIN:VEVENT
DTSTART:20270321T090000
DURATION:PT30M
SUMMARY:其他
END:VEVENT
END:VCALENDAR]]></c:calendar-data>''';

void main() {
  final start = DateTime(2026, 12, 21);
  final end = start.addDays(27);
  test(
    'direct calendar, escaped display name and color use a single depth zero lookup',
    () async {
      final server = _Server([
        _xml(
          _item(
            '$_calendar$_name<i:calendar-color>#1256a9ff</i:calendar-color>',
            href: '/课程',
          ),
        ),
      ]);
      final result = (await server.client.discover()).single;
      expect(result.name, '春季 & 实验课');
      expect(result.url.pathSegments.first, '课程');
      expect(result.url.toString(), endsWith('/'));
      expect(result.color, 0xff1256a9);
      expect(server.requests, [('PROPFIND', '', '0')]);
    },
  );
  test(
    'well-known redirect, principal, deduplicated homes and VEVENT collections on the same origin',
    () async {
      final server = _Server([
        '<html/>',
        NetworkStatus(301, location: '/dav/'),
        _xml(
          _item(
            '<d:current-user-principal><d:href>principal/me/</d:href></d:current-user-principal>',
          ),
        ),
        _xml(
          _item(
            '<c:calendar-home-set><d:href>/cal</d:href><d:href>https://dav.example:443/cal/</d:href></c:calendar-home-set>',
          ),
        ),
        _xml(
          [
            _item(
              '<d:resourcetype><d:collection/></d:resourcetype>',
              href: '/cal/',
            ),
            _item('$_calendar$_name', href: 'class'),
            _item(_calendar, href: 'class/'),
            _item(
              '$_calendar<c:supported-calendar-component-set><c:comp name="VTODO"/></c:supported-calendar-component-set>',
              href: 'todos',
            ),
            _item(_calendar, href: 'disabled', code: 404),
            _item(
              '$_calendar<c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set>',
              href: 'work%20day',
            ),
          ].join(),
        ),
      ]);
      final calendars = await server.client.discover();
      expect(calendars.map((e) => e.name), ['春季 & 实验课', 'work day']);
      expect(calendars.map((e) => e.url.path), [
        '/cal/class/',
        '/cal/work%20day/',
      ]);
      expect(server.requests, [
        ('PROPFIND', '', '0'),
        ('PROPFIND', '/.well-known/caldav', '0'),
        ('PROPFIND', '/dav/', '0'),
        ('PROPFIND', '/dav/principal/me/', '0'),
        ('PROPFIND', '/cal/', '1'),
      ]);
      expect(server.bodies[3], contains('calendar-home-set'));
    },
  );
  test('large listings are parsed away from the UI isolate', () async {
    final server = _Server([
      _xml('${' ' * 65536}${_item(_calendar, href: '/evening/')}'),
    ]);
    expect((await server.client.discover()).single.name, 'evening');
  });
  test(
    'a rejected password and an embedded 401 never retry the credentials',
    () async {
      for (final error in [
        NetworkStatus(401),
        _xml(_item(_calendar, code: 401)),
      ]) {
        final server = _Server([error]);
        await expectLater(
          server.client.discover(),
          throwsA(isA<NetworkStatus>().having((x) => x.code, 'status', 401)),
        );
        expect(server.requests, hasLength(1));
      }
    },
  );
  test(
    'redirects, principal links, collections and stored selections all respect the credential boundary',
    () async {
      for (final href in [
        'https://other.example/course',
        '//dav.example:444/x',
        'http://dav.example',
        'https://user@dav.example',
        '/new?query=bad',
        '/new#bad',
      ]) {
        for (final response in [
          NetworkStatus(307, location: href),
          _xml(
            _item(
              '<d:current-user-principal><d:href>$href</d:href></d:current-user-principal>',
            ),
          ),
          _xml(_item(_calendar, href: href)),
        ]) {
          final server = _Server([response]);
          await expectLater(server.client.discover(), throwsFormatException);
          expect(server.requests, hasLength(1));
        }
        final server = _Server([]);
        await expectLater(
          server.client.read(start, end, calendar: Uri.parse(href)),
          throwsFormatException,
        );
        expect(server.requests, isEmpty);
      }
    },
  );
  test(
    'redirect loops stop early and long chains stop after five hops',
    () async {
      final loop = _Server([
        NetworkStatus(308, location: '/a'),
        NetworkStatus(302, location: '/a'),
      ]);
      await expectLater(loop.client.discover(), throwsFormatException);
      expect(loop.requests, hasLength(2));
      final long = _Server([
        for (int i = 0; i < 6; i++) NetworkStatus(301, location: '/$i'),
      ]);
      await expectLater(long.client.read(start, end), throwsFormatException);
      expect(long.requests, hasLength(6));
    },
  );
  test(
    'a collection without REPORT can list inline data with the same local window, no href replay',
    () async {
      final server = _Server([
        NetworkStatus(405),
        _xml(_item(_entry, href: 'https://other.example/x')),
      ]);
      final raw = await server.client.read(
        start,
        end,
        calendar: Uri.parse('/class'),
      );
      expect(server.requests, [
        ('REPORT', '/class/', '1'),
        ('PROPFIND', '/class/', '1'),
      ]);
      expect(server.bodies.first, contains('<c:time-range'));
      expect(server.bodies.last, contains('calendar-data'));
      final plan = CalDav.preview((raw, Schedule(), start, end));
      expect(plan.schedule.courses.single.name, '实验');
      expect(plan.occurrences, 1);
    },
  );
  test('partial responses cannot become a destructive import', () {
    for (final bad in [
      '<d:response><d:status>HTTP/1.1 503 Error</d:status></d:response>',
      _item('<c:calendar-data/>', code: 403),
      _item('<d:getetag>changed</d:getetag>', href: '/missing.ics'),
      _item('<c:calendar-data>BEGIN:VCALENDAR</c:calendar-data>'),
    ]) {
      final raw = _xml(_item(_entry) + bad);
      expect(
        () => CalDav.preview((raw, Schedule(), start, end)),
        throwsA(anyOf(isA<NetworkStatus>(), isA<FormatException>())),
      );
    }
  });
}
