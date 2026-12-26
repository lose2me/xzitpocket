import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/caldav.dart';
import 'package:xzitpocket/data/caldav_settings.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';

class DavVault extends Device {
  String? record;
  int reads = 0;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method == 'readSecret') {
      reads++;
      expectSync(args, 'caldav');
      return record as T?;
    }
    expectSync(method, 'writeSecret');
    final item = object(args);
    expectSync(item['name'], 'caldav');
    record = item['value'] as String?;
    return null;
  }
}

const davLesson = '''BEGIN:VEVENT
UID:c
SUMMARY:英语
DTSTART:20261221T080000
DURATION:PT45M
RRULE:FREQ=WEEKLY;COUNT=3
END:VEVENT''';
String davReport([String data = davLesson]) =>
    '''<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
<d:response><d:propstat><d:prop>
<c:calendar-data><![CDATA[BEGIN:VCALENDAR
$data
END:VCALENDAR]]></c:calendar-data></d:prop></d:propstat></d:response></d:multistatus>''';

class DavTransport extends Network {
  final methods = <String>[];
  FutureOr<String> Function() reply = () => davReport();
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expectSync(url.origin, 'https://dav.example');
    methods.add(method);
    if (method == 'PROPFIND') {
      return '''<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
<d:response><d:href>/term/</d:href><d:propstat><d:prop>
<d:resourcetype><c:calendar/></d:resourcetype><d:displayname>秋季课程</d:displayname>
</d:prop></d:propstat></d:response></d:multistatus>''';
    }
    return reply();
  }
}

class DavFixture {
  final vault = DavVault();
  final network = DavTransport();
  DateTime now = DateTime(2026, 12, 21, 9);
  late final app = AppModel(
    device: vault,
    persistent: false,
    clock: () => now,
    preferences: {
      'onboarded': true,
      'consentVersion': NexioSession.policyVersion,
    },
  );
  late final sync = CalDavSync(app, network);
  final source = CalDavSource(
    'dav.example',
    'test-user',
    'test-password',
    CalDavCalendar(Uri.parse('https://dav.example/term/'), '秋季课程'),
  );
  Future<void> activate({int hours = 6}) async {
    await sync.bind(source, app.schedule);
    sync.setInterval(hours);
  }
}
