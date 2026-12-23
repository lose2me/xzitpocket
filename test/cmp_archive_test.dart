import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21);
  Json holiday(int day, String name) => {
    'holiday_entries': {
      'entries_2026': jsonEncode([
        {
          'date': start.addDays(day).iso,
          'endDate': '',
          'name': name,
          'type': 0,
          'followDate': '',
          'custom': true,
        },
        {
          'date': start.addDays(day + 4).iso,
          'name': '调休',
          'type': 1,
          'followDate': start.addDays(day).iso,
        },
      ]),
    },
    'holiday_before_course_exclusion': {
      'schema_version': 1,
      'enabled': true,
      'startSection': 6,
      'endSection': 8,
    },
    'holiday_end_course_exclusion': {
      'schema_version': 1,
      'enabled': false,
      'startSection': 1,
      'endSection': 1,
    },
  };
  final bell = jsonEncode({
    'morningSections': 3,
    'afternoonSections': 2,
    'eveningSections': 0,
    'sectionTimes': {'morning_1': '07:30-08:15'},
  });
  final courses = jsonEncode([
    {
      'name': '物理',
      'dayOfWeek': 1,
      'startSection': 1,
      'endSection': 1,
      'startWeek': 1,
      'endWeek': 12,
      'weekType': 0,
      'selectedWeeks': [],
      'isCustomTime': false,
      'colorRes': 4283215696,
    },
  ]);
  Json full() => {
    'schedule_names': jsonEncode(['A', 'A_2']),
    'current_schedule_id': 'A_2',
    'schedule_folders': jsonEncode([
      {
        'id': 'folder_default',
        'name': '组',
        'schedules': ['A'],
      },
    ]),
    'schedule_A_courses': '[]',
    'schedule_A_2_courses': courses,
    'schedule_A_2_class_start_time': '2026/12/21',
    'schedule_time_config_A': 0,
    'schedule_time_config_A_2': 1,
    'time_config_1': bell,
    'holiday_by_schedule': {'A': holiday(1, 'A休息'), 'A_2': holiday(2, 'B休息')},
    'agenda_items': jsonEncode([
      {
        'id': 'repeat',
        'title': '学习',
        'start': '23:35',
        'end': '00:10',
        'date': start.iso,
        'reminder': 30,
        'repeat': {
          'unit': 5,
          'month': 4,
          'monthDays': [17],
        },
      },
      {
        'id': 'exam',
        'title': '线代',
        'date': start.iso,
        'start': '10:00',
        'end': '11:30',
        'location': 'A107',
        'exam': {'seat': '13'},
        'repeat': {'unit': 1},
      },
    ]),
  };
  Archive read(Json data) => Archive.decode(jsonEncode(data));
  test(
    'Android preference backup, including nested agenda and per-schedule holidays',
    () {
      final archive = read(full());
      for (final lib in [
        archive.library,
        Archive.decode(archive.encode()).library,
        read({'version': '1', 'backupId': 'backup_1', 'data': full()}).library,
      ]) {
        expect(lib.schedules.map((s) => s.folder), ['组', '']);
        expect(lib.schedules.first.holidays.first.name, 'A休息');
        expect(lib.active.holidays.first.name, 'B休息');
        expect(lib.active.holidays.last.follow, start.addDays(2));
        expect(object(lib.active.options['before']).integer('startSection'), 6);
        expect(lib.active.start, start);
        expect(lib.active.routine.count, 5);
        expect(lib.active.on(start).single.start, start.at(450));
        expect(lib.active.courses.single.weeks.length, 12);
        expect(lib.agenda.first.reminder, 30);
        expect(lib.agenda.first.span.overnight, isTrue);
        expect(lib.agenda.first.occursOn(DateTime(2027, 4, 17)), isTrue);
        expect(lib.agenda.last.seat, '13');
        expect(lib.agenda.last.repeat, isEmpty);
        expect(lib.agenda.last.occursOn(start.addDays(1)), isFalse);
      }
    },
  );
  test(
    'pre-catalog backups infer names and attach global holidays only to the selected schedule',
    () {
      final data = full()
        ..remove('holiday_by_schedule')
        ..remove('schedule_names')
        ..addAll(holiday(4, '仅本表'));
      final lib = read(data).library;
      expect(lib.schedules.map((e) => e.name), ['A', 'A_2']);
      expect(lib.schedules.first.holidays, isEmpty);
      expect(lib.active.holidays.first.name, '仅本表');
      expect(object(lib.active.options['before']).flag('enabled'), isTrue);
    },
  );
  test(
    'missing agenda preserves local events, explicit empty agenda clears them',
    () {
      final m = AppModel(persistent: false);
      addTearDown(m.dispose);
      m.library.appearance = {'wallpaper': 'wallpaper-abc.img'};
      m.library.agenda.add(
        Agenda(title: 'local', date: start, span: const Span(600, 710)),
      );
      final data = full()..remove('agenda_items');
      final legacy = read(data);
      expect(legacy.hasAgenda, isFalse);
      m.restore(Archive.decode(legacy.encode()));
      expect(m.library.agenda.single.title, 'local');
      expect(m.style['wallpaper'], 'wallpaper-abc.img');
      m.restore(read({...data, 'agenda_items': '[]'}));
      expect(m.library.agenda, isEmpty);
      expect(m.style['wallpaper'], 'wallpaper-abc.img');
    },
  );
  test(
    'single backups and JSON shares round trip holiday settings and class times through their own readers',
    () {
      final single = read({
        'schedule_name': 'Test',
        'time_config': bell,
        'courses': jsonDecode(courses),
        'holiday': holiday(2, '假期'),
        'semester_settings': {'class_start_time': '2026/12/21'},
      });
      expect(single.single, isTrue);
      expect(single.library.active.routine.count, 5);
      final share = ShareFormat.encode(single.library.active);
      expect(() => read(share), throwsFormatException);
      final result = ShareFormat.decode(share, Schedule());
      expect(result.holidays.map((e) => e.name), ['假期', '调休']);
      expect(object(result.options['before']).flag('enabled'), isTrue);
      expect(result.routine.lessons().first.span.start, 450);
    },
  );
  test(
    'pre-date backups keep current_week only if the start date is absent',
    () {
      final data = full()..['schedule_A_2_current_week'] = 6;
      expect(read(data).library.active.start, start);
      data.remove('schedule_A_2_class_start_time');
      final schedule = read(data).library.active;
      expect(schedule.weekAt(DateTime.now()), 6);
      expect(
        Archive.decode(
          Archive(Library(schedules: [schedule])).encode(),
        ).library.active.start,
        schedule.start,
      );
      final single = read({
        'schedule_name': 'T',
        'courses': [],
        'semester_settings': {'current_week': 3},
      });
      expect(single.library.active.weekAt(DateTime.now()), 3);
      data['schedule_A_2_current_week'] = 6.5;
      expect(() => read(data), throwsFormatException);
    },
  );
  test('all old custom-time section formats use the exact clock interval', () {
    for (final slot in [null, 0, 10]) {
      final custom = {
        'name': '值班',
        'dayOfWeek': 4,
        if (slot != null) ...{'startSection': slot, 'endSection': slot},
        'isCustomTime': true,
        'customStartTime': '14:00',
        'customEndTime': '15:30',
      };
      final single = read({
        'schedule_name': 'T',
        'courses': [custom],
      });
      final course = single.library.active.courses.single;
      expect(course.custom!.start, 840);
      expect(course.custom!.end, 930);
      expect(course.toJson(), isNot(contains('startSection')));
    }
  });
  test(
    'broken weeks, missing sections or overflows cannot expand into a full semester',
    () {
      final course = records(jsonDecode(courses)).single;
      for (final change in <Json>[
        {'name': ' '},
        {'dayOfWeek': 1.5},
        {'endSection': 1.3},
        {'startSection': 0},
        {'startWeek': 0},
        {'startWeek': 13},
        {'weekType': 3},
        {
          'selectedWeeks': [2.2],
        },
        {
          'selectedWeeks': [1, 1],
        },
        {'selectedWeeks': null},
        {
          'selectedWeeks': ['2'],
        },
        {
          'selectedWeeks': [3, null],
        },
        {
          'selectedWeeks': [101],
        },
        {'selectedWeeks': 0},
        {'isCustomTime': 'false'},
      ]) {
        final raw = {...course, ...change};
        expect(
          () => read({
            ...full(),
            'schedule_A_2_courses': jsonEncode([raw]),
          }),
          throwsFormatException,
          reason: '$change',
        );
        expect(
          () => read({
            'schedule_name': 'T',
            'courses': [raw],
          }),
          throwsFormatException,
          reason: '$change',
        );
      }
      for (final missing in ['startSection', 'endSection']) {
        final raw = {...course}..remove(missing);
        expect(
          () => read({
            'schedule_name': 'T',
            'courses': [raw],
          }),
          throwsFormatException,
        );
      }
      expect(
        () => read({
          ...full(),
          'schedule_A_2_courses': courses.replaceFirst('4283215696', '1e999'),
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'legacy followWeek uses the bound timetable including its split weeks',
    () {
      final schedule = read({
        'schedule_name': 'A',
        'semester_settings': {'class_start_time': '2026/12/21'},
        'courses': [],
        'teaching_week_reorganizations': {
          'rules': [const WeekRule(1, 3, 2).toJson()],
        },
        'holiday': {
          'holiday_entries': {
            'entries_2026': [
              {
                'date': start.addDays(5).iso,
                'type': 1,
                'followWeek': 1,
                'followWeekday': 4,
                'followDate': '',
              },
              {
                'date': start.addDays(6).iso,
                'type': 1,
                'followWeek': 1,
                'followWeekday': 4,
                'followDate': start.iso,
              },
            ],
          },
        },
      }).library.active;
      expect(schedule.holidays.first.follow, DateTime(2027, 1, 7));
      expect(schedule.holidays.last.follow, start);
      schedule.rules.clear();
      expect(schedule.holidays.first.follow, DateTime(2027, 1, 7));
    },
  );
  test('an invalid holiday date, mapping or role fails the entire archive', () {
    for (final change in <Json>[
      {'endDate': '2026-02-29'},
      {'followDate': '2026-12-32'},
      {'type': 3},
      {'type': 1, 'endDate': '2026-12-26'},
    ]) {
      final entry = {'date': start.iso, 'type': 0, ...change};
      expect(
        () => read({
          'schedule_name': 'T',
          'courses': [],
          'holiday': {
            'holiday_entries': {
              'entries_2026': jsonEncode([entry]),
            },
          },
        }),
        throwsFormatException,
      );
    }
  });
  test(
    'bad folders, invalid bindings and corrupted agenda never fall through to partial restores',
    () {
      for (final extra in [
        {'current_schedule_id': 'none'},
        {'schedule_names': '["missing"]'},
        {'agenda_items': 'null'},
        {'agenda_items': '[42]'},
        {'schedule_time_config_A_2': 1.5},
        {'schedule_A_2_total_weeks': 0},
        {'schedule_folders': '[{"name":"x","schedules":["missing"]}]'},
        {
          'schedule_A_2_teaching_week_reorganizations':
              '{"schema_version":2,"rules":[]}',
        },
        {
          'holiday_by_schedule': {
            'A': {
              'holiday_entries': {'entries_2026': '[null]'},
            },
          },
        },
      ]) {
        expect(
          () => read({...full(), ...extra}),
          throwsFormatException,
          reason: extra.toString(),
        );
      }
    },
  );
}
