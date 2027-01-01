import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/special.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/special_band.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final date = monday.date;
  final lessons = Routine().lessons(date);
  Occurrence timed(int a, int b) =>
      Occurrence(date: date, span: Span(a, b), week: 1, title: '考试');

  test(
    'the tablet height budget includes early lessons, lunch and special bands',
    () {
      final axes = GridAxis.week(
        [lessons, lessons],
        [
          [timed(390, 405)],
          [timed(725, 770)],
        ],
        availableHeight: 984,
        special: [
          {'id': 1, 'name': '午间自习', 'startTime': '13:00', 'endTime': '13:45'},
        ],
      );
      for (final axis in axes) {
        expect(axis.layout.gaps[0]!.height, 120);
        expect(axis.layout.gaps[4]!.height, 60);
        expect(axis.separators.single.name, '晚休');
        expect(axis.layout.bands.single.row.height, 60);
        expect(axis.row, 60);
        expect(axis.height, 984);
        expect(axis.tops.last + axis.row, 984);
        expect(axis.hit(date, axis.height - 1)?.lesson?.index, 12);
      }
    },
  );

  test(
    'short events retain their labels and short windows can still scroll',
    () {
      GridAxis fit(double height) => GridAxis.week(
        [lessons],
        [
          [timed(475, 476), timed(725, 728)],
        ],
        availableHeight: height,
        dividers: false,
      ).single;
      final normal = fit(960);
      expect(normal.layout.gaps[0]!.height, 32);
      expect(normal.layout.gaps[4]!.height, 32);
      expect(normal.height, lessThanOrEqualTo(960));
      expect(fit(480).row, 48);
      expect(fit(480).height, greaterThan(480));
      expect(fit(2000).row, 92);
    },
  );

  test(
    'lunch only expands the occupied minutes and has no divider behind it',
    () {
      final exam = timed(670, 770);
      final a = GridAxis(lessons, [exam]);
      final gap = a.layout.gaps[4]!;
      expect(gap.label, '午休');
      expect(gap.span.toString(), '11:40-12:50');
      expect(gap.height, 84);
      expect(a.tops[4], 300);
      expect(a.separators.single.name, '晚休');
      expect(a.blocks([exam]).single.bottom, gap.bottom);
      expect(a.hit(date, gap.top + 1), isNull);
      for (int n = 700; n < 770; n++) {
        expect(a.minuteAt(a.position(n)), n);
      }
    },
  );

  test(
    'earliest and latest occupied minutes across the week define each shared row',
    () {
      final axes = GridAxis.week(
        [lessons, lessons],
        [
          [timed(720, 735), timed(475, 478)],
          [timed(740, 780), timed(1350, 1355)],
        ],
        dividers: false,
      );
      final a = axes.first;
      expect(identical(a.layout, axes.last.layout), isTrue);
      expect(a.separators, isEmpty);
      expect(a.layout.gaps.values.map((r) => r.label), ['-', '午休', '+']);
      final mid = a.layout.gaps[4]!;
      expect(mid.height, 72);
      expect(a.minuteAt(mid.top), 720);
      expect(a.position(780), mid.bottom);
      expect(a.position(810), mid.bottom);
      expect(a.layout.gaps[0]!.height, 32);
      expect(a.layout.gaps[12]!.height, 32);
      expect(axes.last.position(1355), a.height);
      expect(a.minuteAt(0), 475);
      expect(a.dropTime(date, mid.top, 10)?.span?.start, 720);
    },
  );

  test(
    'long lessons establish scale, and a section that spans two periods expands lunch',
    () {
      const custom = [
        Lesson(1, 0, 1, Span(480, 540), ''),
        Lesson(2, 1, 1, Span(600, 660), ''),
      ];
      final e = Occurrence(
        date: date,
        span: const Span(480, 660),
        week: 1,
        title: '课程',
        course: Course(name: '课程', day: 1, first: 1, last: 2, weeks: [1]),
      );
      final a = GridAxis(custom, [e], row: 50);
      expect(a.layout.gaps[1]?.height, 50);
      expect(a.blocks([e]).single.height, 150);
      expect(a.position(570), 75);
      expect(a.minuteAt(75), 570);
      expect(GridAxis(custom, []).separators.single.name, '午休');
      expect(GridAxis(custom, [], dividers: false).height, 108);
    },
  );

  test(
    '#142 a custom course ending at 20:50 stops at lesson ten, before late activities',
    () {
      final day = [
        ...lessons.take(8),
        const Lesson(9, 2, 1, Span(1140, 1190), ''),
        const Lesson(10, 2, 2, Span(1200, 1250), ''),
      ];
      Occurrence study({bool sections = false, int end = 1250}) {
        final span = Span(1140, end);
        return Occurrence(
          date: date,
          span: span,
          week: 16,
          title: '自习',
          course: Course(
            name: '自习',
            day: 1,
            first: 9,
            last: 10,
            weeks: [16],
            custom: sections ? null : span,
          ),
        );
      }

      final axes = GridAxis.week(
        [day, day, day],
        [
          [study()],
          [study(sections: true)],
          [study(end: 1280)],
        ],
        special: [
          {'startTime': '21:30', 'endTime': '22:00'},
        ],
      );
      final exact = axes.first.blocks([study()]).single;
      final numbered = axes[1].blocks([study(sections: true)]).single;
      final late = axes.last.blocks([study(end: 1280)]).single;
      expect(exact.height, 108);
      expect(exact.top, numbered.top);
      expect(exact.bottom, numbered.bottom);
      expect(exact.bottom, axes.first.tops.last + axes.first.row);
      expect(late.bottom, greaterThan(exact.bottom));
      expect(late.bottom, axes.first.layout.bands.single.row.top);
      expect(late.bottom, lessThan(axes.first.height));
    },
  );

  test('weekday edits keep other ranges and seasonal timetables intact', () {
    final r = Routine({
      'routines': [
        {'effectiveMonth': 1, 'effectiveDay': 1},
        {'effectiveMonth': 7, 'effectiveDay': 1},
      ],
    });
    final next = arrangeDays([], null, '晨读', {1, 2, 4, 6, 7});
    expect(next.map(blockDays), [
      {1, 2},
      {4},
      {6, 7},
    ]);
    expect(next.map((i) => i['id']).toSet().length, 3);
    final oneLess = arrangeDays(next, next[1], '', {});
    expect(oneLess.map(blockDays), [
      {1, 2},
      {6, 7},
    ]);
    final changed = r.withBlocks(date, [
      {
        'name': '早读',
        'items': oneLess,
        'startTime': '07:00',
        'endTime': '07:30',
      },
    ]);
    expect(
      objects(changed.forDate(date)['specialBlocks']).single['name'],
      '早读',
    );
    expect(
      objects(changed.forDate(DateTime(2026, 4))['specialBlocks']),
      isEmpty,
    );
    expect(objects(r.forDate(date)['specialBlocks']), isEmpty);
  });

  testWidgets(
    'a band spans neighbours and writes through to the daily schedule',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture();
      addTearDown(model.dispose);
      model.library.agenda.clear();
      final s = model.schedule;
      s.courses.clear();
      s.routine = Routine({
        'specialBlocks': [
          {
            'id': 8,
            'name': '早读',
            'startTime': '07:00',
            'endTime': '07:30',
            'items': [
              {'id': 1, 'name': '晨读', 'startDay': 1, 'endDay': 3},
            ],
          },
        ],
      });
      await show(t, model, const Home());
      await t.pumpAndSettle();
      expect(find.text('晨读'), findsOneWidget);
      final rect = t.getRect(find.byType(SpecialBand));
      await t.tapAt(Offset(rect.left + 3.5 * rect.width / 7, rect.center.dy));
      await t.pumpAndSettle();
      expect(find.text('添加安排'), findsOneWidget);
      await t.enterText(find.byType(TextField), '小组讨论');
      await t.tap(find.text('一').last);
      await t.tap(find.text('六').last);
      await t.pumpAndSettle();
      await t.tap(find.text('保存'));
      await t.pumpAndSettle();
      expect(find.text('小组讨论'), findsNWidgets(2));
      expect(s.on(date).single.title, '晨读');
      expect(s.on(date.addDays(3)).single.title, '小组讨论');
      expect(s.on(date.addDays(4)), isEmpty);
      expect(s.on(date.addDays(5)).single.title, '小组讨论');
      await t.tap(find.text('晨读'));
      await t.pumpAndSettle();
      expect(find.text('编辑安排'), findsOneWidget);
      await t.tap(find.text('删除安排'));
      await t.pumpAndSettle();
      expect(s.on(date), isEmpty);
      expect(s.on(date.addDays(3)).single.title, '小组讨论');
      await close(t);
    },
  );
}
