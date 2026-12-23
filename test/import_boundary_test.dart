import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21);
  Json example() => Library(
    schedules: [
      Schedule(
        start: start,
        courses: [
          Course(name: '基础实验', day: 1, weeks: [1], note: '自填备注'),
        ],
      ),
    ],
  ).toJson();

  test('only schedule fields survive an old export and a second backup', () {
    final root = example();
    final s = (root['schedules'] as List).single as Json;
    const opaque = {'unused': 'do-not-persist'};
    root['appearance'] = {
      ...opaque,
      'blur': -5,
      'align': 47,
      'room': false,
      'wallpaper': 'wallpaper-abcd.img',
    };
    root['agenda'] = [
      {
        ...opaque,
        'date': start.iso,
        'title': '会议',
        'startTime': '12:40',
        'endTime': '12:50',
        'repeat': {
          ...opaque,
          'unit': 2,
          'days': [1, 3],
        },
      },
    ];
    s['options'] = {
      ...opaque,
      'holidays': true,
      'after': {...opaque, 'enabled': true},
    };
    s['holidays'] = [
      {...opaque, 'date': start.addDays(1).iso, 'type': 1},
    ];
    s['time_config'] = {
      ...opaque,
      'sectionTimes': {...opaque, 'morning_1': '08:10-08:50'},
      'sectionNames': {...opaque, 'morning_1': '一'},
      'weekdayTimes': {
        ...opaque,
        '3': {...opaque, 'morning_1': '08:00-08:40'},
      },
      'routines': [
        {
          ...opaque,
          'name': '常规',
          'effectiveMonth': 1,
          'effectiveDay': 1,
          'specialBlocks': [
            {
              ...opaque,
              'name': '班会',
              'startTime': '06:30',
              'endTime': '07:00',
              'items': [
                {...opaque, 'startDay': 2, 'endDay': 3, 'name': '组会'},
              ],
            },
          ],
        },
      ],
    };
    final archive = Archive.decode(jsonEncode(root));
    final data = archive.library;
    expect(data.appearance, {'blur': 0, 'align': 3, 'room': false});
    expect(data.active.routine.lessons(start).first.name, '一');
    expect(data.active.courses.single.note, '自填备注');
    expect(data.agenda.single.occursOn(start.addDays(2)), isTrue);
    expect(data.active.holidays.single.workday, isTrue);
    for (final output in [
      archive.encode(),
      jsonEncode(data),
      jsonEncode(ShareFormat.encode(data.active)),
    ]) {
      expect(output, isNot(contains('do-not-persist')));
    }
  });

  test('local wallpaper reference is only resolved from a local database', () {
    final root = example();
    root['appearance'] = {'wallpaper': 'wallpaper-abcd.img'};
    expect(
      Library.fromJson(root, local: true).appearance['wallpaper'],
      'wallpaper-abcd.img',
    );
    expect(Archive.decode(jsonEncode(root)).library.appearance, isEmpty);
    root['appearance'] = {'wallpaper': '../wallpaper-abcd.img'};
    expect(Library.fromJson(root, local: true).appearance, isEmpty);
  });

  test(
    'invalid arrays and dates stop the entire import rather than dropping a record',
    () {
      for (final field in ['agenda', 'folders', 'shifts']) {
        for (final bad in [
          1,
          'text',
          null,
          [null],
          {'invalid': true},
        ]) {
          final j = example()..[field] = bad;
          expect(() => Archive.decode(jsonEncode(j)), throwsFormatException);
        }
      }
      final s = Schedule().toJson();
      s['semester_settings'] = {'class_start_time': '2026-02-29'};
      expect(() => Archive.decode(jsonEncode(s)), throwsFormatException);
      expect(() => Archive.read('{"a":1e999}'), throwsFormatException);
    },
  );
}
