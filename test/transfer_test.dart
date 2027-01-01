import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/plain.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/data/schedule_document.dart';
import 'package:xzitpocket/data/transfer.dart';
import 'package:xzitpocket/data/third_party.dart';

class _MemoryNetwork extends Network {
  _MemoryNetwork(this.data);
  Json data;
  String? sent;
  Uri? to;
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    to = url;
    sent = body;
    return jsonEncode(data);
  }
}

void main() {
  final start = DateTime(2026, 9, 2);
  Schedule sample() => Schedule(
    name: '秋季',
    start: start,
    weeks: 19,
    courses: [
      Course(
        name: '实验课,物理; A',
        room: '楼 A 101',
        teacher: '周 老师',
        day: 3,
        weeks: [1, 4, 8],
        custom: const Span(1380, 1470),
        note: '🍀' * 30,
        weekNotes: {4: '加强练习\n补交'},
      ),
      Course(name: '数学', room: 'A', day: 5, weeks: [2, 4], first: 1, last: 2),
    ],
  );
  String ics(String event) =>
      'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nSUMMARY:活动\n$event\nEND:VEVENT\nEND:VCALENDAR';
  test(
    'PR 97 + 98: ICS folds on rune boundaries, restores space, note, sparse weeks, overnight and semester',
    () {
      final s = sample();
      final text = CalendarFormat.encode(s, alarm: 10);
      expect(text, contains('DTEND:20260903T003000'));
      expect(text, contains('TRIGGER:-PT10M'));
      expect(
        const LineSplitter()
            .convert(text)
            .every((line) => utf8.encode(line).length <= 75),
        isTrue,
      );
      final restored = Transfer.decode(text, Schedule());
      expect(restored.start, start);
      expect(restored.weeks, 19);
      expect(restored.courses.length, 2);
      final c = restored.courses.first;
      expect(c.weeks, {1, 4, 8});
      expect(c.noteAt(4), '加强练习\n补交');
      expect(c.note, '🍀' * 30);
      expect(c.name, '实验课,物理; A');
      expect(c.room, '楼 A 101');
      expect(c.teacher, '周 老师');
      expect(c.custom!.duration, 90);
      expect(restored.courses.last.custom, isNull);
      expect(restored.courses.last.last, 2);
    },
  );
  test(
    'external calendar with by-day, limited count, folded lines and EXDATE',
    () {
      final s = Transfer.decode(
        ics(
          'DTSTART:20260902T080000\nDTEND:20260902T084500\nLOCATION: 张老师\nRRULE:FREQ=WEEKLY;COUNT=6;BYDAY=WE,\n FR\nEXDATE:20260909T080000',
        ),
        sample(),
      );
      expect(s.courses.map((e) => e.day), [3, 5]);
      expect(s.courses.first.weeks, {1, 3});
      expect(s.courses.last.weeks, {1, 2, 3});
      expect(s.courses.first.teacher, '张老师');
      expect(s.courses.first.room, '');
    },
  );
  test('legacy calendar has end on same date and missing explicit time', () {
    for (final t in ['003000', '230000']) {
      final s = Transfer.decode(
        ics(
          'DTSTART:20260902T230000\nDTEND:20260902T$t\nLOCATION:教室 王教授',
        ).replaceFirst(
          'VERSION:2.0',
          'VERSION:2.0\nPRODID:-//Nexio Schedule//Course Schedule//CN',
        ),
        sample(),
      );
      expect(s.courses.single.custom!.duration, t == '003000' ? 90 : 1440);
      expect(s.courses.single.room, '教室');
    }
  });
  test('TZID and UTC resolve to the same instant locally', () {
    Schedule from(String a, String b) =>
        Transfer.decode(ics('DTSTART$a\nDTEND$b'), sample());
    final zone = from(
      ';TZID=Asia/Shanghai:20260902T080000',
      ';TZID=Asia/Shanghai:20260902T084500',
    );
    final utc = from(':20260902T000000Z', ':20260902T004500Z');
    expect(
      zone.courses.single.range(zone.routine.lessons()).toString(),
      utc.courses.single.range(utc.routine.lessons()).toString(),
    );
  });
  test('PR 96 + 98: full validation before applying data to a library', () {
    final s = sample();
    final lib = Library(schedules: [s]);
    final json = FileFormat.json.encode(s);
    final loaded = Transfer.decode(json, Schedule());
    expect(loaded.start, start);
    expect(loaded.courses.first.weekNotes[4], '加强练习\n补交');
    expect(loaded.courses.first.color, s.courses.first.color);
    expect(loaded.courses.first.id, isNot(s.courses.first.id));
    final before = Archive(lib).encode();
    for (final weeks in [
      [3, 3],
      [1.5],
      [0],
      [20],
      ['2'],
    ]) {
      final data = ShareFormat.encode(s);
      data['courses'][1]['selectedWeeks'] = weeks;
      expect(
        () => Transfer.apply(
          lib,
          ShareFormat.decode(data, s),
          ImportMode.replace,
        ),
        throwsFormatException,
      );
      expect(Archive(lib).encode(), before);
    }
    Transfer.apply(lib, loaded, ImportMode.create);
    expect(lib.active.name, '秋季 (2)');
    Transfer.apply(lib, s, ImportMode.append);
    expect(lib.active.courses.length, 4);
  });
  test('merge into shorter term fails without partially merging', () {
    final lib = Library(schedules: [Schedule(weeks: 4)]);
    expect(
      () => Transfer.apply(lib, sample(), ImportMode.append),
      throwsFormatException,
    );
    expect(lib.active.courses, isEmpty);
  });
  test('JSON survives custom blocks, rules and holidays', () {
    final s = sample()
      ..rules = [const WeekRule(2, 4, 4)]
      ..holidays = [Holiday(start, start, '节日')]
      ..routine = Routine({
        'specialBlocks': [
          {'name': '早读', 'startTime': '07:20', 'endTime': '07:40'},
        ],
      });
    final restored = Transfer.decode(FileFormat.json.encode(s), Schedule());
    expect(restored.holidayOn(start)!.name, '节日');
    expect(restored.rules.single.cut, 4);
    expect(restored.on(start.addDays(1)).first.title, '早读');
  });
  test(
    'shiguang timeSlots use actual gaps and non-contiguous indices stay aligned',
    () {
      Schedule shiguang(int n) => ShareFormat.decode({
        'courses': [
          {
            'name': '语文',
            'day': 4,
            'startSection': n,
            'position': '教室 1',
            'weeks': [1],
          },
        ],
        'config': {'semesterTotalWeeks': 20},
        'timeSlots': [
          {'number': 1, 'startTime': '08:00', 'endTime': '08:45'},
          {'number': n, 'startTime': '14:05', 'endTime': '14:50'},
        ],
      }, sample());
      expect(shiguang(2).routine.counts, [1, 1, 0]);
      expect(shiguang(3).courses.single.custom!.start, 845);
    },
  );
  test(
    'multilingual section config, sparse parity, merge only identical location and teacher',
    () {
      final s = Transfer.decode(
        'Morning sections=2\n上午時間=1:07:00-07:40，2:07:40-08:20\n物理|A||周一|1|2|1-6(单周)；物理|A||周一|1|2|8;物理|B||周一|1|2|1-4',
        sample(),
      );
      expect(s.routine.lessons().first.span.start, 420);
      expect(s.courses.length, 2);
      expect(s.courses.first.weeks, {1, 3, 5, 8});
      expect(
        Transfer.decode(PlainSchedule.encode(s), sample()).courses.first.weeks,
        {1, 3, 5, 8},
      );
      expect(
        () => Transfer.decode('化学|||1|5|8|1-8\n错误', sample()),
        throwsFormatException,
      );
      expect(() => PlainSchedule.weeks('1-9999999', 20), throwsFormatException);
    },
  );
  test(
    'WakeUp local export retains time slots, color independent names and even weeks',
    () {
      final data = [
        {},
        [
          {'node': 1, 'startTime': '08:00', 'endTime': '08:45'},
        ],
        {'nodes': 1, 'maxWeek': 16, 'startDate': '2026-09-07'},
        [
          {'courseName': '数学', 'id': 5},
        ],
        [
          {
            'id': 5,
            'startNode': 1,
            'day': 4,
            'step': 1,
            'startWeek': 1,
            'endWeek': 6,
            'type': 2,
          },
        ],
      ].map(jsonEncode).join('\n');
      final s = Transfer.decode(data, sample());
      expect(s.courses.single.weeks, {2, 4, 6});
      expect(s.start, DateTime(2026, 9, 7));
    },
  );
  test(
    'PR 101: code lifetime returned by service and shared document omits internal identity',
    () async {
      final api = _MemoryNetwork({'code': '123456', 'expires_in': 900});
      final s = sample();
      final client = ShareCodes(api);
      final created = await client.create(s);
      expect(created.minutes, 15);
      expect(api.sent, isNot(contains(s.courses.first.id)));
      api.data = Archive.read(api.sent!);
      api.data['schedule_name'] = '新名字';
      final received = ScheduleDocument.shared(
        await client.fetch(created.code),
        s,
      );
      expect(received.preview.courses.length, 2);
      expect(received.preview.name, '新名字');
      expect(api.to!.queryParameters['code'], '123456');
      for (final label in ['口令：', '共有コード：', 'Code: ']) {
        await client.fetch('private schedule name\n$label周二晴天\n15 minutes');
        expect(api.to!.queryParameters, {'code': '周二晴天'});
        expect(api.to.toString(), isNot(contains('private')));
      }
      api.to = null;
      await expectLater(
        client.fetch('Unrelated text\nno code'),
        throwsFormatException,
      );
      expect(api.to, isNull);
    },
  );
  test(
    'StarLink accepts numbers in strings without forwarding the share message',
    () async {
      final api = _MemoryNetwork({
        'data': {
          'courses': [
            {
              'name': '绘画',
              'weeks': ['1', '3'],
              'location': '@E3',
              'weekday': '1',
              'startSection': '1',
            },
          ],
          'sectionMinutes': {
            '1': [480, 525],
          },
        },
      });
      final raw = await ThirdParty.fetchStarLink(
        'StarLink 应用名 输入：Ab-345（分享课表）',
        client: api,
      );
      final s = ScheduleDocument.starLink(raw, sample()).preview;
      expect(s.courses.first.room, 'E3');
      expect(s.courses.first.weeks, {1, 3});
      expect(api.to!.pathSegments.last, 'Ab-345');
    },
  );

  test(
    'StarLink merges adjacent sections first, then matching weeks without merging rooms or teachers',
    () {
      Json item(
        int n,
        List<int> weeks, {
        int? end,
        String teacher = '老师',
        String room = 'A',
      }) => {
        'name': ' 物理 ',
        'teacher': teacher,
        'location': '@$room',
        'weekday': 3,
        'startSection': n,
        'endSection': end ?? n,
        'weeks': weeks,
      };
      final raw = jsonEncode({
        'data': {
          'courses': [
            item(2, [3, 1]),
            item(1, [1, 3, 3]),
            item(2, [1, 3]),
            item(1, [2, 4], end: 2),
            item(4, [1, 3]),
            item(1, [1], teacher: '助教'),
            item(1, [1], room: 'B'),
            item(1, [1], teacher: '无', room: ''),
          ],
        },
      });
      final s = ScheduleDocument.starLink(raw, sample()).preview;
      expect(s.courses, hasLength(5));
      final course = s.courses.first;
      expect(course.name, '物理');
      expect((course.first, course.last), (1, 2));
      expect(course.weeks, {1, 2, 3, 4});
      expect(s.courses.last.teacher, '未知教师');
      expect(s.courses.last.room, '未排地点');
    },
  );

  test(
    'bad rows fail the entire third-party import and unlabelled captions stay local',
    () async {
      final net = _MemoryNetwork({});
      for (final input in [
        'StarLink 私人信息',
        '打开 StarLink 输入：短',
        'https://example.org/?secret=123456',
      ]) {
        await expectLater(
          ThirdParty.fetchStarLink(input, client: net),
          throwsFormatException,
        );
      }
      expect(net.to, isNull);
      final ok = {
        'name': '音乐',
        'weekday': 1,
        'startSection': 1,
        'weeks': [1],
      };
      for (final invalid in [
        null,
        '',
        {...ok, 'weeks': '1,2'},
        {
          ...ok,
          'weeks': [1.2],
        },
        {...ok, 'weeks': []},
      ]) {
        final raw = jsonEncode({
          'data': {
            'courses': [ok, invalid],
          },
        });
        expect(
          () => ScheduleDocument.starLink(raw, sample()),
          throwsFormatException,
        );
      }
      expect(
        () => ScheduleDocument.parse(
          '音乐|||1|1|2|1-2',
          sample(),
          wakeUpOnly: true,
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'WakeUp keeps independent ownTime ranges even when bell numbers are sparse',
    () {
      Json own(String start, String end, int week) => {
        'id': 5,
        'startNode': 99,
        'day': 4,
        'ownTime': true,
        'startTime': start,
        'endTime': end,
        'startWeek': week,
        'endWeek': week,
      };
      final raw = [
        {},
        [
          {'node': 3, 'startTime': '08:00', 'endTime': '08:45'},
        ],
        {'nodes': 3, 'maxWeek': 16, 'tableName': '春季'},
        [
          {'courseName': '数学', 'id': 5},
        ],
        [
          own('10:00', '10:45', 1),
          own('10:00', '10:45', 2),
          own('11:00', '11:50', 1),
        ],
      ].map(jsonEncode).join('\n');
      final s = ScheduleDocument.parse(raw, sample(), wakeUpOnly: true).preview;
      expect(s.name, '春季');
      expect(s.courses, hasLength(2));
      expect(s.courses.first.weeks, {1, 2});
      expect(s.courses.first.custom!.start, 600);
      expect(s.courses.last.custom!.start, 660);
    },
  );
}
