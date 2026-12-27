import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/mcp/edit.dart';
import 'package:xzitpocket/data/mcp/query.dart';
import 'package:xzitpocket/domain/day.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/special.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/routines.dart';
import 'support.dart';

Json block(String name, String start, String end, [int? day]) => {
  'name': name,
  'startTime': start,
  'endTime': end,
  if (day != null)
    'items': [
      {'name': name, 'startDay': day, 'endDay': day},
    ],
};

void main() {
  final first = monday.date;
  test(
    'suggestion follows the first bell, including odd minutes and midnight',
    () {
      expect(Routine().suggestedBlock.toString(), '07:20-08:00');
      Routine starting(String at) => Routine({
        'sectionTimes': {'morning_1': '$at-08:45'},
      });
      expect(starting('07:53').suggestedBlock.toString(), '07:13-07:53');
      expect(starting('00:24').suggestedBlock.toString(), '00:00-00:40');
      expect(specialTime('07:00', '07:00'), isNull);
    },
  );

  test('a shared boundary and unrelated weekdays do not require a warning', () {
    final plan = Routine({
      'specialBlocks': [
        block('晨读', '07:30', '08:00', 1),
        block('操课', '07:40', '07:55', 2),
        block('跑步', '07:10', '07:30', 1),
      ],
    })..setDay(3, {'morning_1': '07:45-08:30'});
    expect(plan.specialOverlaps(), isEmpty);
    plan.setDay(2, {'morning_1': '07:54-08:30'});
    final hit = plan.specialOverlaps().single;
    expect(hit.weekday, 2);
    expect(hit.lesson!.relative, 1);
    expect(hit.block, '操课');
    plan.validate();
  });

  test(
    'an overnight band has one occurrence, two visible days and one widget interval',
    () {
      final activity = block('', '23:47', '00:28', 1);
      final s = Schedule(
        start: first,
        routine: Routine({
          'specialBlocks': [activity],
        }),
      );
      final entries = s.on(first);
      final tomorrow = first.addDays(1);
      expect(entries.single.title, '特殊课程');
      expect(entries.single.end, tomorrow.at(28));
      expect(s.on(tomorrow), isEmpty);
      final next = DayPlan(
        date: tomorrow,
        now: tomorrow.at(18),
        schedule: s,
        today: s.on(tomorrow),
        yesterday: entries,
      );
      expect(next.active.single, same(entries.single));
      expect(next.columns().single.start, 0);
      expect(next.columns().single.end, 28);
      final axis = GridAxis.week(
        [s.lessonsOn(first)],
        [[]],
        special: [activity],
      ).single;
      expect(axis.layout.bands.single.row.span.duration, 41);
      final reminder = ReminderPlan(
        schedule: s,
        settings: {},
        widget: {},
        now: tomorrow.at(11),
      ).build(daysAhead: 3);
      expect(
        objects(reminder['events']).single['end'],
        tomorrow.at(28).millisecondsSinceEpoch,
      );
    },
  );

  test(
    'late Sunday conflicts with early Monday, but not the same Sunday morning',
    () {
      final plan = Routine({
        'specialBlocks': [
          block('晚读', '23:45', '00:15', 7),
          block('点名', '00:10', '00:40', 1),
          block('早读', '00:05', '00:10', 7),
        ],
      });
      final conflict = plan.specialOverlaps().single;
      expect({conflict.otherBlock, conflict.block}, {'晚读', '点名'});
      expect(conflict.lesson, isNull);
    },
  );

  test(
    'MCP reads and writes the same overnight block and rejects zero length',
    () {
      final s = Schedule(start: first);
      final create = <String, dynamic>{
        'name': '自习',
        'start_time': '23:10',
        'end_time': '00:30',
        'days': [1],
      };
      ScheduleEdit(s, first, create).run('add_special_course');
      expect(s.on(first).single.end, first.addDays(1).at(30));
      final result = ScheduleQuery(s, first).call('get_special_blocks', {});
      expect(objects(result['specialBlocks']).single['overnight'], isTrue);
      expect(
        () => ScheduleEdit(s, first, {
          ...create,
          'end_time': '23:10',
        }).run('add_special_course'),
        throwsFormatException,
      );
      expect(s.on(first), hasLength(1));
    },
  );

  test('section overlap reports the local period index and weekday', () {
    final r = Routine()..setDay(5, {'afternoon_1': '11:30-12:15'});
    expect(
      r.validate,
      throwsA(
        isA<SectionOverlap>()
            .having((e) => e.first.relative, 'morning section', 4)
            .having((e) => e.second.relative, 'afternoon section', 1)
            .having((e) => e.weekday, 'weekday', 5),
      ),
    );
  });

  Future<AppModel> open(WidgetTester t, Routine routine) async {
    setup(t, const Size(400, 860));
    final m = fixture();
    addTearDown(m.dispose);
    m.schedule.routine = routine;
    await show(t, m, const RoutinesPage());
    await t.tap(find.text('默认作息'));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> tap(WidgetTester t, Finder action) async {
    await t.ensureVisible(action);
    await t.pumpAndSettle();
    await t.tap(action);
    await t.pumpAndSettle();
  }

  Future<void> save(WidgetTester t) async {
    // The pinned action stays visible while the timetable scrolls below it.
    await t.tap(find.byTooltip('保存'));
    await t.pumpAndSettle();
  }

  testWidgets(
    'warning retains the draft, back cancels and only an explicit confirmation writes',
    (t) async {
      final old = Routine({
        'specialBlocks': [block('早读', '07:40', '08:15')],
      });
      final m = await open(t, old);
      await t.enterText(find.byType(TextField), '改名');
      await save(t);
      expect(find.text('上午第1节 与 早读'), findsOneWidget);
      await tap(t, find.text('返回修改'));
      expect(m.schedule.routine, same(old));
      expect(find.text('改名'), findsOneWidget);
      await save(t);
      await tap(t, find.text('仍然保存'));
      expect(m.schedule.routine.data.str('name'), '改名');
      expect(m.schedule.routine.specialOverlaps(), hasLength(1));
      await close(t);
    },
  );

  testWidgets(
    'ordinary lesson conflict takes precedence over a special warning',
    (t) async {
      final old = Routine({
        'specialBlocks': [block('自习', '08:40', '09:10')],
      });
      final m = await open(t, old);
      await tap(t, find.text('08:00-08:45'));
      t
          .widget<NexioNumberPicker>(find.byType(NexioNumberPicker).at(2))
          .controller
          .jumpToValue(9);
      await t.pumpAndSettle();
      await tap(t, find.text('确定'));
      final firstLesson = find.text('08:00-09:45');
      expect(firstLesson.hitTestable(), findsOneWidget);
      final position = t.getCenter(firstLesson);
      await save(t);
      expect(find.textContaining('上午第1节 与 上午第2节'), findsOneWidget);
      expect(find.text('仍然保存'), findsNothing);
      await tap(t, find.text('完成'));
      expect(m.schedule.routine, same(old));
      expect(firstLesson.hitTestable(), findsOneWidget);
      expect(t.getCenter(firstLesson), position);
      await close(t);
    },
  );

  testWidgets(
    'unnamed block, arrangement cancellation and plan save are separate steps',
    (t) async {
      final m = await open(t, Routine());
      await t.scrollUntilVisible(
        find.text('暂无特殊课程'),
        330,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, find.text('暂无特殊课程'));
      expect(find.byType(NexioNumberPicker), findsNWidgets(4));
      await tap(t, find.text('保存'));
      await tap(t, find.text('07:20–08:00'));
      await tap(t, find.text('还没有安排，点这里添加'));
      expect(find.text('周一–周五'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '晨跑');
      await tap(t, find.text('保存').last);
      expect(find.text('晨跑'), findsOneWidget);
      await tap(t, find.text('取消'));
      expect(find.text('晨跑'), findsNothing);
      expect(m.schedule.routine.data['specialBlocks'], isNull);
      await save(t);
      final item = Routine.sortedBlocks(m.schedule.routine.data).single;
      expect(item.blockTitle, '特殊课程');
      expect(objects(item['items']), isEmpty);
      expect(item.blockTime.toString(), '07:20-08:00');
      await close(t);
    },
  );
}
