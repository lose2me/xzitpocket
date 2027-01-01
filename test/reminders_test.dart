import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/data/calendar_export.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/messages.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21);
  final lecture = Course(
    name: '高等数学（上）',
    room: '第一教学楼 204室',
    teacher: '教师甲',
    note: '内部课程备注',
    day: 1,
    first: 1,
    last: 2,
    weeks: [1, 2],
  );
  final overnight = Course(
    name: '天文观测',
    day: 1,
    weeks: [1],
    custom: const Span(1380, 1470),
  );
  final exam = Agenda(
    title: '考试',
    date: start,
    span: const Span(780, 840),
    seat: '32',
    reminder: 15,
    note: '内部考试备注',
  );
  Json plan({
    Json settings = const {'enabled': true},
    Json widget = const {},
    List<Agenda> agenda = const [],
    List<Course>? courses,
    DateTime? now,
    List<Holiday> holidays = const [],
    int days = 3,
  }) => ReminderPlan(
    schedule: Schedule(
      start: start,
      courses: courses ?? [lecture],
      holidays: holidays,
    ),
    now: now ?? start,
    settings: settings,
    widget: widget,
    agenda: agenda,
  ).build(daysAhead: days);
  List<Json> alarms(Json data) => objects(data['alarms']);

  test('widget periods do not expose course query identifiers', () {
    final data = plan(courses: [lecture, overnight], agenda: [exam]);
    final events = objects(data['events']);
    expect(
      events.where((e) => e.containsKey('section')).single['section'],
      '第1-2节',
    );
    for (final event in events) {
      expect(event.keys, isNot(contains('id')));
      expect(event.keys, isNot(contains('index')));
      expect(event.keys, isNot(contains('first')));
      expect(event.keys, isNot(contains('last')));
    }
  });

  test(
    'a week before the semester has an explanation even without classes',
    () {
      final data = plan(now: start.addDays(-1), courses: []);
      final days = object(object(data['widget'])['emptyDays']);
      expect(days['2026-12-20'], '学期暂未开始');
      expect(days['2026-12-21'], isNull);
    },
  );

  test('widget headers follow the civil day and the selected language', () {
    final widget = object(
      ReminderPlan(
        schedule: Schedule(start: start, courses: [lecture]),
        now: start,
        settings: const {},
        widget: const {},
        messages: const Messages({
          '周一': 'Mon',
          '还有%d节课': '%d more classes',
          '没有其他课程': 'No other classes',
        }),
      ).build(daysAhead: 1)['widget'],
    );
    expect((widget['weekdays'] as List).first, 'Mon');
    expect(object(widget['labels'])['more'], '%d more classes');
    expect(object(widget['labels'])['noMore'], 'No other classes');
    expect(object(widget['weekTitles'])[start.iso], '第1周');
  });

  test(
    'the third section agrees across reminders, widgets and calendar exports',
    () {
      final schedule = Schedule(
        start: start,
        routine: Routine({
          'quickTimeEnabled': false,
          'longBreakEnabled': false,
          'sectionTimes': <String, String>{},
        }),
        courses: [
          Course(name: '高等数学', day: 1, weeks: [1], first: 3, last: 3),
        ],
      );
      final data = ReminderPlan(
        schedule: schedule,
        settings: {'enabled': true, 'period': 10},
        widget: const {},
        now: start,
      ).build(daysAhead: 1);
      final next = alarms(data).singleWhere((alarm) => alarm['kind'] == 'next');
      expect(next['time'], start.at(580).millisecondsSinceEpoch);
      final calendar = object(
        jsonDecode(CalendarEvent.native((schedule, null))),
      );
      for (final plan in [data, calendar]) {
        final event = objects(plan['events']).single;
        expect(event['begin'], start.at(600).millisecondsSinceEpoch);
        expect(event['end'], start.at(645).millisecondsSinceEpoch);
      }
      expect(
        CalendarFormat.encode(schedule),
        contains('DTSTART:20261221T100000'),
      );
    },
  );

  test('class focus keeps prior modes and sends only classes to the rule', () {
    expect(ClassFocusMode.read({}), ClassFocusMode.silent);
    expect(ClassFocusMode.read({'dnd': true}), ClassFocusMode.priority);
    for (final mode in ClassFocusMode.values) {
      final data = plan(
        settings: {'enabled': true, 'dnd': true, 'focusMode': mode.index},
        courses: [
          lecture,
          Course(name: '并行课', day: 1, weeks: [1], custom: const Span(530, 650)),
        ],
        agenda: [exam],
        widget: {'agenda': true},
      );
      final settings = object(data['settings']);
      expect(settings['dnd'], isTrue);
      expect(settings['focusMode'], mode.index);
      final events = objects(data['events']);
      final classes = events.where((e) => e.flag('course'));
      expect(classes.map((e) => e['end']), [
        start.at(580).millisecondsSinceEpoch,
        start.at(650).millisecondsSinceEpoch,
      ]);
      expect(
        events.singleWhere((e) => e.flag('agenda')).flag('course'),
        isFalse,
      );
    }
    final off = plan(settings: {'dnd': true});
    expect(object(off['settings'])['dnd'], isFalse);
  });

  group('widget date change', () {
    List<DateTime> switches(Json data) => numbers(
      object(data['widget'])['tomorrowAt'],
    ).map((time) => DateTime.fromMillisecondsSinceEpoch(time)).toList();

    const reminders = {'enabled': true, 'tomorrow': true, 'summary': 660};

    test(
      'both switches are required and a free day does not need an alarm',
      () {
        expect(switches(plan()), isEmpty);
        expect(switches(plan(settings: {'tomorrow': true})), isEmpty);
        final empty = plan(settings: reminders, courses: []);
        expect(alarms(empty), isEmpty);
        expect(switches(empty), [start.at(660), start.addDays(1).at(660)]);
      },
    );

    test('advance only after all visible events, never before the summary', () {
      expect(switches(plan(settings: reminders)).first, start.at(660));
      final ordinary = plan(settings: reminders, agenda: [exam]);
      expect(switches(ordinary).first, start.at(660));
      expect(objects(ordinary['events']).single.flag('course'), isTrue);
      expect(alarms(ordinary).any((e) => e['kind'] == 'agenda'), isTrue);
      final mixed = plan(
        settings: reminders,
        agenda: [exam],
        widget: {'agenda': true},
      );
      expect(switches(mixed).first, start.at(840));
      expect(objects(mixed['events']).last.flag('agenda'), isTrue);
      expect(object(object(mixed['widget'])['labels'])['more'], '还有%d项安排');
      expect(
        switches(
          plan(settings: reminders, agenda: [exam], widget: {'agenda': false}),
        ).first,
        start.at(660),
      );
    });

    test('overnight carry prevents flipping early on both dates', () {
      final data = plan(
        settings: {...reminders, 'summary': 0},
        courses: [overnight],
      );
      expect(switches(data), [start.addDays(1).at(30)]);
      final reopened = plan(
        settings: {...reminders, 'summary': 1},
        courses: [overnight],
        now: start.addDays(1),
      );
      expect(switches(reopened).first, start.addDays(1).at(30));
    });
  });

  group('manual repost (#85)', () {
    Json? active(
      DateTime time, {
      List<Course>? courses,
      Json config = const {},
    }) => ReminderPlan(
      schedule: Schedule(start: start, courses: courses ?? [lecture]),
      settings: {'enabled': true, 'finish': true, 'tomorrow': true, ...config},
      now: time,
      widget: {},
      agenda: [exam],
    ).currentLive();
    test('only a live phase is sent, with its original identity', () {
      final now = start.at(480);
      final current = active(now)!;
      final alarm = alarms(current).single;
      expect(alarm['kind'], 'live');
      expect(alarm['identity'], lecture.id);
      expect(alarm['time'], now.millisecondsSinceEpoch);
      expect(current['events'], isNull);
      expect(object(current['labels'])['liveChannel'], '课中提醒');
      expect(jsonEncode(current), isNot(contains('内部')));
      expect(alarms(active(start.at(511))!).single['time'], alarm['time']);
      expect(active(start.at(479)), isNull);
      expect(active(start.at(580)), isNull);
    });
    test('respects disabled, end-only, overnight and overlap', () {
      expect(active(start.at(500), config: {'enabled': false}), isNull);
      expect(active(start.at(500), config: {'live': false}), isNull);
      expect(active(start.at(500), config: {'period': 10}), isNull);
      expect(
        active(
          start.at(570),
          config: {'period': 10, 'activity': false},
        )!['promote'],
        isFalse,
      );
      expect(
        alarms(active(start.addDays(1).at(13), courses: [overnight])!),
        hasLength(1),
      );
      expect(active(start.addDays(1).at(30), courses: [overnight]), isNull);
      final courses = [
        lecture,
        Course(name: '并行', day: 1, first: 2, last: 3, weeks: [1]),
      ];
      expect(alarms(active(start.at(530), courses: courses)!), hasLength(1));
      expect(alarms(active(start.at(535), courses: courses)!), hasLength(2));
      final intermission = active(
        start.at(530),
        courses: courses,
        config: {'perSection': true},
      );
      expect(alarms(intermission!).single['title'], contains('课间休息'));
    });
  });

  test('tomorrow opens the week, upcoming and live open today (#31, #28)', () {
    final list = alarms(
      plan(
        now: start.addDays(-1),
        settings: {
          'enabled': true,
          'tomorrow': true,
          'finish': true,
          'period': 10,
        },
      ),
    );
    expect(list.map((a) => a['kind']), ['summary', 'next', 'live', 'finish']);
    expect(list.map((a) => a['target']), [
      'week/${start.iso}',
      ...List.filled(3, 'day/${start.iso}'),
    ]);
    expect(
      list.map((a) => a['time']),
      [
        start.addDays(-1).at(1260),
        start.at(460),
        start.at(570),
        start.at(580),
      ].map((t) => t.millisecondsSinceEpoch),
    );
    expect(list[1]['body'], contains('教师甲'));
  });
  test(
    'the evening of an overnight lesson is retained after midnight (#76)',
    () {
      final list = alarms(
        plan(courses: [overnight], now: start.addDays(1).at(9)),
      );
      expect(list.single['kind'], 'live');
      expect(
        list.single['end'],
        start.addDays(1).at(30).millisecondsSinceEpoch,
      );
      expect(
        alarms(plan(courses: [overnight], now: start.addDays(1).at(31))),
        isEmpty,
      );
    },
  );
  test(
    'course controls are independent of exam reminders and desktop visibility',
    () {
      final p = plan(
        settings: {'enabled': false, 'dnd': true},
        agenda: [exam],
        widget: {'teacher': false, 'agenda': false},
      );
      expect(object(p['settings']).flag('dnd'), isFalse);
      expect(alarms(p).single['kind'], 'agenda');
      expect(alarms(p).single['body'], contains('座位 32'));
      expect(alarms(p).single['time'], start.at(765).millisecondsSinceEpoch);
      expect(objects(p['events']).single['teacher'], '');
      final raw = jsonEncode(p);
      expect(raw, isNot(contains('教师甲')));
      expect(raw, isNot(contains('内部')));
      expect(jsonEncode(p['events']), isNot(contains('考试')));
    },
  );
  test('holidays cancel course alarms but never cancel a personal event', () {
    final item = plan(agenda: [exam], holidays: [Holiday(start, start, '元旦')]);
    expect(alarms(item).single['title'], '考试');
    final shifted = plan(
      holidays: [
        Holiday(start, start, '放假'),
        Holiday(start.addDays(1), start.addDays(1), '补课', follow: start),
      ],
    );
    expect(
      alarms(shifted).first['time'],
      start.addDays(1).at(460).millisecondsSinceEpoch,
    );
  });
  test(
    'remembered leads do not shorten a full class and zero is a single finish notification',
    () {
      List<Json> events(bool beforeEnd, int minutes, {bool finish = false}) =>
          alarms(
            plan(
              settings: {
                'enabled': true,
                'next': false,
                'beforeEnd': beforeEnd,
                'period': minutes,
                'finish': finish,
              },
            ),
          );
      expect(
        events(false, 10).single['time'],
        start.at(480).millisecondsSinceEpoch,
      );
      expect(
        events(true, 10).single['time'],
        start.at(570).millisecondsSinceEpoch,
      );
      for (final finish in [false, true]) {
        final alarm = events(true, 0, finish: finish).single;
        expect(alarm['kind'], 'finish');
        expect(alarm['time'], start.at(580).millisecondsSinceEpoch);
      }
    },
  );

  test('a countdown cannot start before the lesson', () {
    final list = alarms(
      plan(settings: {'enabled': true, 'period': 180, 'next': false}),
    );
    expect(list.single['time'], start.at(480).millisecondsSinceEpoch);
  });
  test('compact labels leave originals intact by default (#69, #84)', () {
    final full = ShortLabel({});
    expect(full.course(lecture.name), lecture.name);
    expect(full.room(lecture.room), lecture.room);
    final compact = ShortLabel({'scope': 3, 'aliases': '高等数学（上）=高数\n第一教学楼=主楼'});
    expect(compact.course(lecture.name), '高数');
    expect(compact.room(lecture.room), '主楼204');
    expect(compact.room('第二教学楼 322室'), '二教322');
    expect(ShortLabel({'scope': 1}).course(lecture.name), lecture.name);
    final limited = plan(settings: {'scope': 3, 'aliases': '机密=缩写'});
    expect(jsonEncode(limited), isNot(contains('机密')));
  });
  test('a reminder more than a day ahead rolls over to the preceding week', () {
    final event = Agenda(
      title: '交稿',
      date: start.addDays(2),
      span: const Span(510, 540),
      reminder: 2880,
    );
    final list = alarms(plan(settings: {}, agenda: [event]));
    expect(list.single['time'], start.at(510).millisecondsSinceEpoch);
  });
  test('a 30-day lead time schedules the reminder a full month in advance', () {
    final day = start.addDays(30);
    final item = Agenda(
      title: '学期末考试',
      date: day,
      span: const Span(780, 840),
      seat: '09',
      reminder: 30 * 1440,
    );
    final list = alarms(
      plan(settings: {}, agenda: [Agenda.fromJson(item.toJson())], days: 31),
    );
    expect(list.single['time'], start.at(780).millisecondsSinceEpoch);
    expect(list.single['end'], day.at(840).millisecondsSinceEpoch);
  });

  test('weekly repeats respect an inclusive end date and count limit', () {
    final task = Agenda(
      title: '复习',
      date: start,
      span: const Span(600, 630),
      reminder: 0,
      repeat: {
        'unit': 2,
        'interval': 2,
        'count': 3,
        'days': [1, 3],
        'until': start.addDays(16).iso,
      },
    );
    final list = alarms(plan(settings: {}, agenda: [task], days: 30));
    expect(
      list.map((a) => a['time']),
      [0, 2, 14].map((d) => start.addDays(d).at(600).millisecondsSinceEpoch),
    );
  });
  test(
    'per-section intervals retain one class, including a real break (#111)',
    () {
      final data = plan(
        settings: {'enabled': true, 'perSection': true, 'finish': true},
      );
      final list = alarms(data);
      expect(list.map((e) => e['kind']), [
        'next',
        'live',
        'live',
        'live',
        'finish',
      ]);
      final phases = list.where((e) => e['kind'] == 'live');
      final starts = [480, 525, 535], ends = [525, 535, 580];
      expect(
        phases.map((e) => e['time']),
        starts.map((v) => start.at(v).millisecondsSinceEpoch),
      );
      expect(
        phases.map((e) => e['end']),
        ends.map((v) => start.at(v).millisecondsSinceEpoch),
      );
      expect(phases.map((e) => e['title']), [
        '第1节 高等数学（上）',
        '课间休息 高等数学（上）',
        '第2节 高等数学（上）',
      ]);
      expect(objects(data['events']), hasLength(1));
      final resumed = alarms(
        plan(
          now: start.at(527),
          settings: {'enabled': true, 'perSection': true},
        ),
      );
      expect(resumed.first.str('title'), startsWith('课间休息'));
      expect(resumed, hasLength(2));
      final end = alarms(
        plan(
          now: start.at(580),
          settings: {'enabled': true, 'perSection': true},
        ),
      );
      expect(end, isEmpty);
    },
  );

  test(
    'zero-minute breaks, late starts and custom times do not create false gaps',
    () {
      final s = Schedule(start: start, courses: [lecture, overnight]);
      s.routine.data['shortBreak'] = 0;
      final list = alarms(
        ReminderPlan(
          schedule: s,
          settings: {
            'enabled': true,
            'perSection': true,
            'next': false,
            'period': 8,
          },
          widget: {},
          now: start,
        ).build(daysAhead: 2),
      );
      expect(
        list.map((a) => a['time']),
        [517, 562, 1462].map((n) => start.at(n).millisecondsSinceEpoch),
      );
      expect(
        list.map((a) => a['end']),
        [525, 570, 1470].map((n) => start.at(n).millisecondsSinceEpoch),
      );
      expect(list.last.str('title'), '天文观测');
      expect(list.any((a) => a.str('title').contains('课间')), isFalse);
    },
  );
}
