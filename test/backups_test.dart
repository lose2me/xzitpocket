import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/backups.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

const folder = '/remote.php/dav/NexioSchedule/backups/';
const name = 'backup_20261201_150000.json';

class _Dav extends Network {
  final requests = <String>[];
  final contents = <String, String>{};
  bool created = false;
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expect(url.host, 'dav.example.com');
    expect(headers['Authorization'], startsWith('Basic '));
    requests.add(method);
    if (method == 'PROPFIND') {
      if (url.path == folder && headers['Depth'] == '0' && !created) {
        throw NetworkStatus(404);
      }
      return '''<d:multistatus xmlns:d="DAV:">
      <d:response><d:href>${folder}backup_20261001_120000.json</d:href></d:response>
      <d:response><d:href>https://other.example/${folder}backup_20260101_090000.json</d:href></d:response>
      <d:response><d:href>$folder$name</d:href></d:response>
      <d:response><d:href>../backup_20260101_070000.json</d:href></d:response>
      <d:response><d:href>$folder$name</d:href></d:response>
      </d:multistatus>''';
    }
    if (method == 'MKCOL') created = true;
    if (method == 'PUT') {
      expect(headers['If-None-Match'], '*');
      contents[url.path] = body!;
    }
    if (method == 'GET') return contents[url.path]!;
    if (method == 'DELETE') contents.remove(url.path);
    return '';
  }
}

void main() {
  test(
    'local backups are atomic, distinct, and do not include a wallpaper reference',
    () async {
      final directory = await Directory.systemTemp.createTemp();
      addTearDown(() => directory.delete(recursive: true));
      final local = LocalBackups(directory);
      final lib = Library(
        appearance: {'wallpaper': 'private.img', 'fontSize': 14},
      );
      final files = await Future.wait([
        local.create(Archive(lib)),
        local.create(Archive(lib, single: true)),
      ]);
      expect(await local.list(), hasLength(2));
      expect((await local.read(files.first)).library.appearance, {
        'fontSize': 14,
      });
      expect((await local.read(files.last)).single, true);
      expect(lib.appearance['wallpaper'], 'private.img');
      await local.remove(files.last);
      expect(await local.list(), [files.first]);
      await expectLater(local.read('../$name'), throwsFormatException);
      await expectLater(local.remove('unrelated.txt'), throwsFormatException);
    },
  );
  test(
    'DAV directory response only accepts a direct child of the target and validates before I/O',
    () async {
      final client = _Dav();
      final dav = WebDavBackups(
        'https://dav.example.com/remote.php/dav/',
        'test',
        'application-password',
        client: client,
      );
      expect(await dav.connect(), isFalse);
      expect(client.requests, ['PROPFIND', 'PROPFIND']);
      expect(await dav.list(), [name, 'backup_20261001_120000.json']);
      expect(backupLabel(name), '2026/12/01 15:00:00');
      final file = await dav.create(Archive(Library()));
      expect(client.requests, contains('MKCOL'));
      expect(client.contents.keys.single, '$folder$file');
      expect((await dav.read(file)).library.schedules, hasLength(1));
      await dav.remove(file);
      expect(client.contents, isEmpty);
      final length = client.requests.length;
      await expectLater(dav.read('../$name'), throwsFormatException);
      await expectLater(
        dav.remove('https://other.example/$name'),
        throwsFormatException,
      );
      expect(length, client.requests.length);
      for (final url in [
        'http://dav.example.com',
        'https://x:y@dav.example.com',
        'https://dav.example.com/?key=test',
      ]) {
        expect(() => WebDavBackups(url, 'user', 'pw'), throwsFormatException);
      }
      expect(
        () => WebDavBackups(
          'https://dav.example.com',
          'test',
          'pw',
          path: '../../',
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'PR 54/55/60: the day before a holiday suppresses matching slots, final day selectively restores',
    () {
      final start = DateTime(2026, 12, 28);
      final s = Schedule(
        start: start,
        courses: [
          for (final d in [4, 5, 6, 7]) ...[
            Course(name: '早', day: d, weeks: [1]),
            Course(name: '午', day: d, weeks: [1], first: 5, last: 6),
            Course(
              name: '晚',
              day: d,
              weeks: [1],
              custom: const Span(1120, 1480),
            ),
          ],
        ],
        holidays: [Holiday(start.addDays(4), start.addDays(5), '元旦')],
        options: {
          'before': {'enabled': true, 'startSection': 5, 'endSection': 12},
          'after': {'enabled': true, 'startSection': 9, 'endSection': 9},
        },
      );
      expect(s.on(start.addDays(3)).single.title, '早');
      expect(s.on(start.addDays(4)), isEmpty);
      expect(s.on(start.addDays(5)).single.title, '晚');
      expect(s.on(start.addDays(6)), hasLength(3));
      s.holidays.add(Holiday(start.addDays(6), start.addDays(6), '延长'));
      expect(s.on(start.addDays(5)), isEmpty);
      expect(s.on(start.addDays(6)).single.title, '晚');
      final empty = Holiday.fromJson({
        'date': '2026-12-31',
        'name': '补课',
        'type': 1,
      });
      expect(empty.workday, isTrue);
      expect(empty.toJson()['type'], 1);
      s.holidays.add(empty);
      expect(s.on(start.addDays(3)).single.title, '早');
    },
  );
}
