import 'package:xml/xml.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'calendar.dart';
import 'dav.dart';
import 'network.dart';

/// RFC 4791 calendar-query against a calendar collection URL supplied by
/// the user. A range is mandatory, so a personal DAV account is never dumped.
class CalDav {
  CalDav(
    String collection,
    String user,
    String password, {
    this.client = const Network(),
  }) : account = DavAccount(collection, user, password);
  final DavAccount account;
  final Network client;

  static String _utc(DateTime date) {
    final d = date.toUtc();
    return '${d.iso.replaceAll('-', '')}T${digits(d.hour)}${digits(d.minute)}${digits(d.second)}Z';
  }

  Future<String> read(DateTime start, DateTime last) async {
    if (last.isBefore(start) || last.daysFrom(start.monday) >= 700) {
      throw const FormatException('请选择不超过 100 周的日期范围');
    }
    final bounds = 'start="${_utc(start.date)}" end="${_utc(last.addDays(1))}"';
    final body =
        '''<?xml version="1.0" encoding="utf-8"?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><c:calendar-data><c:expand $bounds/></c:calendar-data></d:prop>
  <c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">
    <c:time-range $bounds/>
  </c:comp-filter></c:comp-filter></c:filter>
</c:calendar-query>''';
    return client.request(
      account.base,
      method: 'REPORT',
      headers: {
        ...account.headers,
        'Depth': '1',
        'Content-Type': 'application/xml; charset=utf-8',
      },
      body: body,
    );
  }

  static Schedule parse((String, Schedule, DateTime, DateTime) input) {
    final (response, base, start, last) = input;
    final records = <String>{};
    for (final item in DavAccount.responses(response)) {
      for (final status in item.childElements.where(
        (c) => c.name.local == 'propstat',
      )) {
        final info = status.childElements
            .where((c) => c.name.local == 'status')
            .firstOrNull
            ?.innerText;
        if (info != null && !RegExp(r'\s2\d\d(?:\s|$)').hasMatch(info)) {
          continue;
        }
        for (final prop in status.childElements.where(
          (c) => c.name.local == 'prop',
        )) {
          for (final data in prop.childElements.where(
            (c) => c.name.local == 'calendar-data',
          )) {
            final calendar = data.innerText.trim();
            if (calendar.startsWith('BEGIN:VCALENDAR') &&
                calendar.contains('BEGIN:VEVENT')) {
              records.add(calendar);
            }
          }
        }
      }
    }
    if (records.isEmpty) throw const FormatException('在所选日期内没有找到日历课程');
    return CalendarFormat.decode(
      records.join('\r\n'),
      base,
      from: start,
      through: last,
      // A holiday or birthday in a mixed calendar is not an 08:00 lesson.
      includeAllDay: false,
    )..name = 'CalDAV 导入课表';
  }
}
