import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/countdown.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/plans.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/routines.dart';
import 'support.dart';

void main() {
  test(
    'holiday ranges compare local calendar days including the final night',
    () {
      final last = DateTime(2028, 1, 1);
      final holiday = Holiday(DateTime(2027, 12, 31, 12), last, '跨年');
      final custom = Holiday(last, last, '自定义');
      final schedule = Schedule(holidays: [holiday, custom]);
      expect(schedule.holidayOn(DateTime(2027, 12, 30, 23, 59)), isNull);
      expect(schedule.holidayOn(DateTime(2027, 12, 31)), same(holiday));
      expect(holiday.covers(last.at(1439)), isTrue);
      expect(schedule.holidayOn(last.at(1439)), same(custom));
      expect(schedule.holidayOn(last.addDays(1)), isNull);
      schedule.holidays.remove(custom);
      expect(schedule.holidayOn(last), same(holiday));
      schedule.options['holidays'] = false;
      expect(schedule.holidayOn(last), isNull);
    },
  );

  test(
    'trimming short labels and truncating long ones preserve whole runes',
    () {
      expect(limited(' 早读 ', 2), '早读');
      expect(limited(' 早🌅课 ', 2), '早🌅');
      expect(limited('🌅', 1), '🌅');
      expect(limited('   '), isEmpty);
    },
  );

  final first = monday.date;
  final friday = first.addDays(4);
  final saturday = first.addDays(5);
  final meeting = Course(name: '物理', day: 5, first: 1, last: 2, weeks: [1]);
  Routine early() => Routine()..setDay(5, {'morning_1': '07:50-08:35'});

  test(
    'a make-up day moves classes without moving the agenda to another week',
    () {
      final date = first.addDays(12);
      final schedule = Schedule(
        start: first,
        routine: early(),
        courses: [meeting],
        holidays: [Holiday(date, date, '补课', follow: friday)],
      );
      final agenda = Agenda(
        title: '自习',
        date: date,
        span: const Span(720, 765),
      );
      final day = schedule.day(date);
      final entries = day.entries(agenda: [agenda]);
      expect(day.courseDate, friday);
      expect(day.lessons.first.span.start, 470);
      expect(entries.map((e) => e.week), [1, 2]);
      expect(entries.map((e) => e.date), [date, date]);
      expect(entries.first.span.start, 470);
      expect(entries.last.agenda, same(agenda));

      schedule.routine.setDay(5, {'morning_1': '07:35-08:20'});
      expect(schedule.on(date).single.span.start, 455);
      schedule.holidays.clear();
      expect(schedule.on(date, agenda: [agenda]).single.agenda, same(agenda));
    },
  );

  test(
    '#3 only changed times are stored and independent of other weekdays',
    () {
      final r = early();
      expect(r.lessons(friday).first.span.start, 470);
      expect(r.lessons(friday)[1].span.start, 535);
      expect(r.lessons(first).first.span.start, 480);
      r.data['shortBreak'] = 12;
      expect(r.lessons(friday)[1].span.start, 537);
      final s = Schedule(start: first, routine: r, courses: [meeting]);
      final restored = Library.fromJson(
        object(jsonDecode(jsonEncode(Library(schedules: [s])))),
      ).active;
      expect(restored.on(friday).single.span.toString(), '07:50-09:42');
      expect(restored.routine.lessons(first).first.span.start, 480);
      expect(restored.routine.customDays, {5});
      expect(restored.routine.lessons(friday).first.span.start, 470);
    },
  );

  test(
    'season changes and make-up days use one routine for grid, reminders and countdown',
    () {
      final routine = early().withPlans([
        {...early().data, 'effectiveMonth': 1, 'effectiveDay': 1},
        {
          'effectiveMonth': 7,
          'effectiveDay': 1,
          'weekdayTimes': {
            '5': {'morning_1': '07:40-08:25'},
          },
        },
      ]);
      final s = Schedule(
        start: first,
        courses: [meeting],
        routine: routine,
        holidays: [
          Holiday(friday, friday, '停课'),
          Holiday(saturday, saturday, '补课', follow: friday),
        ],
      );
      expect(s.on(friday), isEmpty);
      expect(s.lessonsOn(saturday).first.span.start, 460);
      expect(s.on(saturday).single.span.start, 460);
      expect(s.routine.lessons(DateTime(2027, 1, 1)).first.span.start, 470);
      expect(
        Countdown.intervals(
          s.on(saturday).single,
          routine,
          perSection: true,
        ).first.span.end,
        505,
      );
      final plan = ReminderPlan(
        schedule: s,
        settings: {'enabled': true, 'perSection': true},
        widget: {},
        now: first,
      ).build(daysAhead: 7);
      final alarms = objects(plan['alarms']);
      expect(alarms.map((v) => v['kind']), ['next', 'live', 'live', 'live']);
      expect(alarms.first['time'], saturday.at(440).millisecondsSinceEpoch);
      expect(alarms.first['begins'], saturday.at(460).millisecondsSinceEpoch);
      expect(alarms.last['end'], saturday.at(580).millisecondsSinceEpoch);
      expect(objects(plan['events']).single['start'], '07:40');
    },
  );

  test(
    'conflicting weekday is rejected even in a future season, dropping a section clears its override',
    () {
      final r = early();
      expect(
        () => r.withPlans([
          ...r.plans,
          {
            'effectiveMonth': 7,
            'weekdayTimes': {
              '6': {'morning_2': '08:40-09:10'},
            },
          },
        ]),
        throwsFormatException,
      );
      final smaller = r.withCounts([0, 4, 4]);
      expect(smaller.customDays, isEmpty);
      expect(
        smaller.withCounts([4, 4, 4]).lessons(friday).first.span.start,
        480,
      );
      r.setDay(5, {'morning_1': '17:50-08:35'});
      expect(r.validate, throwsFormatException);
    },
  );

  test(
    'one common row height with day-specific selection and projected times',
    () {
      final s = Schedule(
        start: first,
        routine: early(),
        courses: [
          Course(name: '物理', day: 1, weeks: [1]),
          Course(name: '早读', day: 1, weeks: [1], custom: const Span(430, 470)),
          Course(name: '数学', day: 5, weeks: [1]),
          Course(name: '间操', day: 5, weeks: [1], custom: const Span(515, 535)),
        ],
      );
      final entries = [s.on(first), s.on(friday)];
      final dates = [s.lessonsOn(first), s.lessonsOn(friday)];
      final axes = GridAxis.week(dates, entries);
      expect(axes.first.tops, axes.last.tops);
      expect(axes.first.height, axes.last.height);
      expect(
        axes.first.blocks(entries.first).last.top,
        axes.last.blocks(entries.last).first.top,
      );
      expect(axes.last.blocks(entries.last).last.height, greaterThan(20));
      expect(
        axes.last.hit(friday, axes.first.tops.first + 1)?.lesson?.span.start,
        470,
      );
      final timeline = GridAxis.week(dates, entries, timeline: true, hour: 60);
      expect(timeline.last.blocks(entries.last).first.top, 470);
    },
  );

  test(
    '#34 special blocks are ordered by the clock, including single digit hours',
    () {
      final r = Routine({
        'specialBlocks': [
          {'name': '午休', 'startTime': '13:00', 'endTime': '13:30'},
          {'name': '早读', 'startTime': '7:00', 'endTime': '07:30'},
          {'name': '午餐', 'startTime': '12:00', 'endTime': '12:30'},
        ],
      });
      expect(objects(r.toJson()['specialBlocks']).map((v) => v['name']), [
        '早读',
        '午餐',
        '午休',
      ]);
    },
  );

  testWidgets(
    'weekday editor can reset just one lesson without mutating the saved plan until both saves',
    (tester) async {
      setup(tester, const Size(390, 844));
      final m = fixture();
      m.schedule.routine = early();
      await show(tester, m, const RoutinesPage());
      Future<void> tap(String label) async {
        final action = find.text(label).last;
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      await tap('默认作息');
      await tester.scrollUntilVisible(
        find.text('按星期调整'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('按星期调整');
      await tap('07:50-08:35');
      await tap('恢复默认时间');
      await tap('确定');
      expect(find.text('07:50-08:35'), findsNothing);
      await tester.tap(find.byTooltip('保存'));
      await tester.pumpAndSettle();
      expect(m.schedule.routine.customDays, {5});
      await tester.tap(find.byTooltip('保存'));
      await tester.pumpAndSettle();
      expect(m.schedule.routine.customDays, isEmpty);
      await close(tester);
      m.dispose();
    },
  );
}
