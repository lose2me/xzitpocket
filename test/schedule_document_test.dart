import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/import_target.dart';
import 'package:xzitpocket/data/schedule_document.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21);
  const file = '''BEGIN:VCALENDAR
BEGIN:VEVENT
UID:holiday
DTSTART;VALUE=DATE:20261201
SUMMARY:节日
END:VEVENT
BEGIN:VEVENT
UID:c
DTSTART:20261221T070000
DURATION:PT45M
SUMMARY:数学
LOCATION:A-101｜张老师
RRULE:FREQ=WEEKLY;COUNT=5
END:VEVENT
BEGIN:VEVENT
UID:bonus
DTSTART:20270125T070000
DURATION:PT45M
SUMMARY:数学
LOCATION:A-101｜张老师
END:VEVENT
END:VCALENDAR''';
  final active = Schedule(name: '当前', start: start.addDays(-28));
  final source = Schedule(
    name: '导入',
    start: start,
    courses: [
      Course(id: 'cdav_source', name: '测试', day: 1, weeks: [1]),
    ],
    drafts: [CourseDraft(id: 'cdav_other', name: '未排')],
  );
  test(
    'new ICS term is derived from actual classes, grouping different UIDs and keeping a separate routine',
    () {
      final lib = Library(schedules: [active]);
      final f = ScheduleDocument.parse('\ufeff$file', active);
      final s = f.preview;
      expect((s.start, s.weeks), (start, 6));
      expect(s.courses.single.weeks, {1, 2, 3, 4, 5, 6});
      expect(s.courses.single.custom.toString(), '07:00-07:45');
      expect(s.courses.single.id, isNot(startsWith('cdav_')));
      ScheduleDocument.install(lib, '  春季 ', null, s);
      expect(lib.active, same(s));
      expect(s.name, '春季');
      s.routine.data['morningStartHour'] = 7;
      expect(active.routine.lessons().first.span.start, 480);
    },
  );
  test(
    'WakeUp and StarLink use the named timetable when the file omits a term or clock',
    () {
      final wake = [
        {},
        [],
        {'tableName': '春季'},
        [
          {'courseName': '力学', 'id': 2},
        ],
        [
          {'id': 2, 'day': 2, 'startWeek': 1, 'endWeek': 1},
        ],
      ].map(jsonEncode).join('\r\n');
      final star = jsonEncode({
        'data': {
          'courses': [
            {
              'name': '力学',
              'weekday': 2,
              'startSection': 1,
              'weeks': [1],
            },
          ],
        },
      });
      final docs = [
        ScheduleDocument.parse('\ufeff$wake', active),
        ScheduleDocument.starLink(star, active),
      ];
      expect(docs.first.provider, ScheduleProvider.wakeUp);
      expect(docs.first.preview.name, '春季');
      expect(docs.last.provider, ScheduleProvider.starLink);
      for (final doc in docs) {
        final old = Schedule(
          name: '春季',
          start: start.addDays(14),
          weeks: 5,
          routine: Routine({'morningStartHour': 7}),
          folder: '课程',
          options: {'before': 4},
          smartWeekend: true,
          showInactive: false,
          holidays: [Holiday(start, start, '假日')],
        );
        final lib = Library(schedules: [active, old]);
        final target = ImportTarget(old);
        final result = doc.prepare(target);
        expect(lib.active, same(active));
        expect(result.start, old.start);
        expect(result.weeks, old.weeks);
        expect(result.routine.lessons().first.span.start, 420);
        expect(result.smartWeekend, isTrue);
        expect(result.showInactive, isFalse);
        expect(result.options, old.options);
        expect(result.holidays, old.holidays);
        expect(result.courses.single.name, '力学');
        expect(doc.preview.start, active.start);
        expect(doc.preview.routine.lessons().first.span.start, 480);
        ScheduleDocument.install(lib, old.name, target, result);
        expect(lib.active.folder, old.folder);
        expect(lib.schedules.first, same(active));
      }
    },
  );
  test(
    'overwrite maps to the named inactive term, preserves non-Monday semester and excludes outside events',
    () {
      final previous = Schedule(
        name: '目标',
        start: start.addDays(2),
        weeks: 3,
        folder: '课程',
        routine: Routine({'morningStartHour': 7}),
        options: {'before': 4},
        showInactive: false,
        smartWeekend: true,
        holidays: [Holiday(start, start, '假日')],
        courses: [
          Course(name: '旧', day: 1, weeks: [1]),
        ],
      );
      final lib = Library(schedules: [active, previous]);
      final document = ScheduleDocument.parse(file, active);
      final target = ImportTarget(previous);
      final s = document.prepare(target);
      expect(previous.courses.single.name, '旧');
      expect(s.courses.single.custom, isNull);
      expect(s.courses.single.weeks, {1, 2, 3});
      ScheduleDocument.install(lib, previous.name, target, s);
      expect(lib.active, same(s));
      expect(lib.schedules.first, same(active));
      expect((s.start, s.weeks, s.folder), (previous.start, 3, '课程'));
      expect(s.holidays.single.name, '假日');
      expect(s.showInactive, isFalse);
      expect(s.smartWeekend, isTrue);
      expect(s.options['before'], 4);
    },
  );
  test(
    'ICS overwrite maps the two parts of a teaching week without moving paused meetings',
    () {
      final previous = Schedule(
        start: start.addDays(2),
        weeks: 3,
        rules: [const WeekRule(1, 3, 3)],
        courses: [
          Course(name: '旧', day: 1, weeks: [1]),
        ],
      );
      final target = ImportTarget(previous);
      final thursdays = file.replaceFirst('20261221T', '20261231T');
      final result = ScheduleDocument.parse(thursdays, active).prepare(target);
      expect((result.start, result.weeks), (previous.start, 3));
      expect(result.courses.single.weeks, {1, 2, 3});
      expect(result.on(DateTime(2026, 12, 24)), isEmpty);
      expect(result.on(DateTime(2026, 12, 31)), isEmpty);
      for (final day in [7, 14, 21]) {
        expect(result.on(DateTime(2027, 1, day)).single.title, '数学');
      }
      final paused = thursdays.replaceFirst('COUNT=5', 'COUNT=1');
      expect(
        () => ScheduleDocument.parse(paused, active).prepare(target),
        throwsFormatException,
      );
      expect(previous.courses.single.name, '旧');
    },
  );
  test(
    'invalid events and empty windows cannot replace an existing schedule',
    () {
      final old = Schedule(
        name: '旧',
        start: DateTime(2025),
        courses: [
          Course(name: '保留', day: 1, weeks: [1]),
        ],
      );
      expect(
        () => ScheduleDocument.parse(file, active).prepare(ImportTarget(old)),
        throwsFormatException,
      );
      expect(old.courses.single.name, '保留');
      for (final raw in [
        '',
        '[]',
        '<html/>',
        'BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:x\nEND:VEVENT\nEND:VCALENDAR',
        file.replaceAll('DURATION:PT45M', 'DURATION:PT50H'),
      ]) {
        expect(() => ScheduleDocument.parse(raw, old), throwsFormatException);
      }
    },
  );
  test('an empty target derives the term but uses its own clocks', () {
    final old = Schedule(
      start: DateTime(2020),
      routine: Routine({'morningStartHour': 7}),
    );
    final s = ScheduleDocument.parse(file, active).prepare(ImportTarget(old));
    expect((s.start, s.weeks), (start, 6));
    expect(s.courses.single.custom, isNull);
  });
  test(
    'shared JSON has no authority to inject private identifiers, including drafts',
    () {
      final data = ShareFormat.encode(source);
      for (final item in data['courses'] as List) {
        item['id'] = 'cdav_injected';
        item['lastModified'] = 12;
      }
      final s = ScheduleDocument.parse(jsonEncode(data), active).preview;
      expect(s.courseCount, 2);
      for (final c in s.allCourses) {
        expect(c.id, isNot(startsWith('cdav_')));
        expect(c.modified, isNot(12));
      }
      final restored = Archive.decode(
        Archive(Library(schedules: [source])).encode(),
      );
      expect(restored.library.active.courses.single.id, 'cdav_source');
      expect(restored.library.active.drafts.single.id, 'cdav_other');
    },
  );
  test(
    'a stale dialog cannot create a duplicate or overwrite a different or edited target',
    () {
      final lib = Library(schedules: [active, source]);
      final next = ScheduleDocument.parse(file, active).preview;
      final old = ImportTarget(source);
      expect(
        () => ScheduleDocument.install(lib, source.name, null, next),
        throwsFormatException,
      );
      expect(
        () => ScheduleDocument.install(lib, active.name, old, next),
        throwsFormatException,
      );
      expect(
        () => ScheduleDocument.install(lib, '   ', null, next),
        throwsFormatException,
      );
      source.options['before'] = 3;
      expect(
        () => ScheduleDocument.install(lib, source.name, old, next),
        throwsFormatException,
      );
      lib.schedules[1] = Schedule(name: source.name);
      expect(
        () => ScheduleDocument.install(lib, source.name, old, next),
        throwsFormatException,
      );
      expect(lib.active, same(active));
      expect(lib.schedules, hasLength(2));
    },
  );
}
