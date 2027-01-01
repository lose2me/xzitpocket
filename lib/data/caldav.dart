import 'dart:isolate';
import 'package:xml/xml.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'calendar.dart';
import 'dav.dart';
import 'network.dart';

part 'caldav_xml.dart';

class _NotCalDav extends DavException {
  const _NotCalDav() : super('该地址不是 CalDAV 服务');
}

class CalDavCalendar {
  const CalDavCalendar(this.url, this.name, [this.color]);
  final Uri url;
  final String name;
  final int? color;
}

/// Read-only discovery and import. Only the user-supplied HTTPS origin
/// can receive this account's Authorization header, including after redirects.
class CalDav {
  CalDav(
    String server,
    String user,
    String password, {
    this.client = const Network(),
  }) : account = DavAccount(normalize(server), user.trim(), password);

  final DavAccount account;
  final Network client;

  static String normalize(String server) {
    final raw = server.trim();
    return raw.contains('://') ? raw : 'https://$raw';
  }

  Uri _resolve(Uri base, String href) {
    final uri = DavAccount.validate(base.resolve(href).toString());
    if (uri.origin != account.base.origin) {
      throw const DavException('日历地址与服务器不同源，已停止连接');
    }
    return uri;
  }

  static Uri _collection(Uri uri) =>
      uri.path.endsWith('/') ? uri : Uri.parse('$uri/');

  Future<(Uri, String)> _request(
    String method,
    Uri uri,
    String body,
    int depth,
  ) async {
    final visited = <Uri>{};
    while (visited.length < 6 && visited.add(uri)) {
      try {
        final result = await client.request(
          uri,
          method: method,
          body: body,
          headers: {
            ...account.headers,
            'Depth': '$depth',
            'Content-Type': 'application/xml; charset=utf-8',
            'Accept': 'application/xml, text/xml',
          },
        );
        return (uri, result);
      } on NetworkStatus catch (e) {
        if (!const {301, 302, 303, 307, 308}.contains(e.code)) rethrow;
        final next = e.location;
        if (next == null || next.trim().isEmpty) break;
        uri = _resolve(uri, next.trim());
      }
    }
    throw const DavException('重定向次数过多');
  }

  static const _namespaces =
      'xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"';
  static String _props(String fields) =>
      '''<?xml version="1.0" encoding="utf-8"?>
<d:propfind $_namespaces xmlns:ical="http://apple.com/ns/ical/">
<d:prop>$fields</d:prop></d:propfind>''';

  static const _calendarInfo =
      '<d:resourcetype/><d:displayname/><c:supported-calendar-component-set/><ical:calendar-color/>';
  Future<(Uri, List<_DavItem>)> _find(
    Uri uri,
    String fields, {
    int depth = 0,
  }) async {
    final (base, xml) = await _request('PROPFIND', uri, _props(fields), depth);
    if (!xml.trimLeft().startsWith('<') || !xml.contains('multistatus')) {
      throw const _NotCalDav();
    }
    return (
      base,
      xml.length < 65536
          ? _directory(xml)
          : await Isolate.run(() => _directory(xml)),
    );
  }

  Future<List<CalDavCalendar>> discover() async {
    final start = account.base;
    final wellKnown = start.resolve('/.well-known/caldav');
    for (final uri in {start, wellKnown}) {
      try {
        final calendars = await _discoverAt(uri);
        if (calendars.isNotEmpty) return calendars;
      } on NetworkStatus catch (e) {
        if (uri == wellKnown ||
            !const {400, 403, 404, 405, 500, 501}.contains(e.code)) {
          rethrow;
        }
      } on _NotCalDav {
        if (uri == wellKnown) rethrow;
      }
    }
    throw const DavException('没有找到可用的日历');
  }

  Future<List<CalDavCalendar>> _discoverAt(Uri uri) async {
    final (start, items) = await _find(
      uri,
      '<d:current-user-principal/>$_calendarInfo',
    );
    for (final item in items) {
      if (item.calendar) {
        return [item.describe(_collection(_resolve(start, item.href)))];
      }
    }
    final principal = items
        .expand((i) => i.links('current-user-principal'))
        .firstOrNull;
    if (principal == null) return [];
    final (base, properties) = await _find(
      _resolve(start, principal),
      '<c:calendar-home-set/>',
    );
    final homes = properties
        .expand((i) => i.links('calendar-home-set'))
        .map((link) => _collection(_resolve(base, link)))
        .toSet();
    final calendars = <Uri, CalDavCalendar>{};
    for (final home in homes) {
      final (root, items) = await _find(home, _calendarInfo, depth: 1);
      for (final item in items) {
        if (!item.calendar || item.href.isEmpty) continue;
        final url = _collection(_resolve(root, item.href));
        calendars.putIfAbsent(url, () => item.describe(url));
      }
    }
    return calendars.values.toList();
  }

  static String _utc(DateTime date) {
    final d = date.toUtc();
    return '${d.iso.replaceAll('-', '')}T${digits(d.hour)}${digits(d.minute)}${digits(d.second)}Z';
  }

  Future<String> read(
    DateTime start,
    DateTime last, {
    Uri? calendar,
    Schedule? term,
  }) async {
    if (!CalendarFormat.validRange(start, last, term: term)) {
      throw const DavException('请选择不超过 100 周的日期范围');
    }
    final collection = _collection(
      _resolve(account.base, calendar?.toString() ?? ''),
    );
    final bounds = 'start="${_utc(start.date)}" end="${_utc(last.addDays(1))}"';
    const data = '<d:getetag/><c:calendar-data/>';
    final body =
        '''<?xml version="1.0" encoding="utf-8"?>
<c:calendar-query $_namespaces>
  <d:prop>$data</d:prop>
  <c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">
    <c:time-range $bounds/>
  </c:comp-filter></c:comp-filter></c:filter>
</c:calendar-query>''';
    try {
      return (await _request('REPORT', collection, body, 1)).$2;
    } on NetworkStatus catch (e) {
      if (!const {400, 405, 415, 501}.contains(e.code)) rethrow;
      // Older servers only support listing the selected collection. Apply
      // the same local window and never GET event URLs from the response.
      return (await _request(
        'PROPFIND',
        collection,
        _props('<d:resourcetype/>$data'),
        1,
      )).$2;
    }
  }

  static Schedule parse((String, Schedule, DateTime, DateTime) input) =>
      preview(input).schedule;

  static CalendarImport preview(
    (String, Schedule, DateTime, DateTime) input, {
    bool deriveTerm = false,
  }) {
    final (response, base, start, last) = input;
    return CalendarFormat.plan(
      _DavItem.documents(response),
      base,
      from: start,
      through: last,
      source: CalendarSource.calDav,
      deriveTerm: deriveTerm,
    );
  }
}
