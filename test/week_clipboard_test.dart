import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/drag_preview.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_card.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final src = find.byKey(const ValueKey('drag-source-2026-12-21'));
  final bar = find.byType(NexioShortcutBar);
  void expectSingleLift(WidgetTester t) {
    expect(
      find.byWidgetPredicate((w) => w is ScheduleCard && w.floating),
      findsOneWidget,
    );
    final transform = find.descendant(
      of: find.byType(LiftedCourse),
      matching: find.byType(Transform),
    );
    expect(
      t.widget<Transform>(transform.first).transform.entry(0, 0),
      closeTo(1.08, .001),
    );
  }

  Future<AppModel> open(
    WidgetTester t, {
    bool timeline = false,
    bool custom = false,
    bool reduced = false,
  }) async {
    setup(t, const Size(360, 780));
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduced);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final m = fixture();
    addTearDown(m.dispose);
    m.library.agenda.clear();
    m.style['timeline'] = timeline;
    m.schedule.courses = [
      Course(
        name: '高等数学',
        id: 'source',
        day: 1,
        weeks: [1, 3],
        first: 1,
        last: 2,
        custom: custom ? const Span(480, 580) : null,
        room: 'A101',
        teacher: '李老师',
        weekNotes: const {1: '随堂测验', 3: '报告'},
      ),
    ];
    await show(t, m, const Home());
    await t.pumpAndSettle();
    return m;
  }

  Future<void> action(WidgetTester t, String name) async {
    await t.tap(find.byTooltip(name));
    await t.pumpAndSettle();
  }

  Future<void> hold(WidgetTester t) async {
    await t.longPress(src);
    await t.pumpAndSettle();
  }

  Future<void> copy(WidgetTester t) async {
    await hold(t);
    await action(t, '复制课程');
    expect(find.text('已复制'), findsOneWidget);
  }

  Offset target(WidgetTester t, [int day = 5]) => Offset(
    t
        .getCenter(
          find.descendant(
            of: weekdayRow,
            matching: find.text(monday.add(Duration(days: day - 1)).shortDate),
          ),
        )
        .dx,
    t.getTopLeft(src).dy + 26,
  );

  Future<void> paste(WidgetTester t, {int day = 5}) async {
    await t.longPressAt(target(t, day));
    await t.pumpAndSettle();
    expect(find.byTooltip('添加'), findsOneWidget);
    await action(t, '粘贴');
    expect(find.text('选择「高等数学」的粘贴范围'), findsOneWidget);
  }

  testWidgets(
    'the toolbar appears before release and follows through without reopening',
    (t) async {
      await open(t);
      final finger = await t.startGesture(t.getCenter(src));
      await t.pump(const Duration(milliseconds: 310));
      expect(bar, findsNothing);
      await t.pump(const Duration(milliseconds: 20));
      await t.pump(const Duration(milliseconds: 180));
      expect(bar, findsOneWidget);
      expectSingleLift(t);
      final before = t.getCenter(bar);
      await finger.up();
      await t.pump();
      expect((before - t.getCenter(bar)).distance, lessThan(1));
      await t.pumpAndSettle();
      expect(t.getSize(bar), const Size(186, 57));
      expect(t.getBottomLeft(bar).dy, closeTo(t.getTopLeft(src).dy - 10, .5));
      await t.tapAt(const Offset(5, 660));
      await t.pumpAndSettle();
      expect(bar, findsNothing);
      await close(t);
    },
  );

  for (final reduce in [true, false]) {
    testWidgets('drag takes over during shortcut exit, reduced=$reduce', (
      t,
    ) async {
      final m = await open(t, reduced: reduce);
      final finger = await t.startGesture(t.getCenter(src));
      await t.pump(const Duration(milliseconds: 350));
      await t.pump(const Duration(milliseconds: 500));
      expect(bar, findsOneWidget);
      await finger.moveBy(const Offset(96, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 55));
      expect(bar, reduce ? findsNothing : findsOneWidget);
      if (!reduce) {
        expectSingleLift(t);
        final opacity = t
            .widgetList<Opacity>(
              find.ancestor(of: bar, matching: find.byType(Opacity)),
            )
            .first
            .opacity;
        expect(opacity, inExclusiveRange(0, 1));
      }
      expect(find.byKey(const ValueKey('drag-landing')), findsOneWidget);
      await finger.moveBy(const Offset(2, 0));
      await t.pump(const Duration(milliseconds: 80));
      await t.pump();
      expect(bar, findsNothing);
      await finger.up();
      await t.pumpAndSettle();
      expect(bar, findsNothing);
      expect(m.schedule.on(monday.date.addDays(2)).single.title, '高等数学');
      await close(t);
    });
  }
  for (final reduce in [true, false]) {
    testWidgets(
      'paste flight keeps original in place and scales the copy, reduced=$reduce',
      (t) async {
        final m = await open(t, reduced: reduce);
        final from = t.getCenter(src);
        await copy(t);
        await paste(t);
        await t.tap(find.text('当前周'));
        await t.pump();
        final course = m.schedule.courses.last;
        expect(course.day, 5);
        expect((course.first, course.last), (1, 2));
        expect(course.weeks, {1});
        final card = find.byKey(ValueKey('drag-${course.id}-2026-12-25'));
        final moving = find.byType(SettlingCourse);
        expect(moving, reduce ? findsNothing : findsOneWidget);
        if (!reduce) {
          await t.pump(const Duration(milliseconds: 360));
          final mid = t.getCenter(card);
          expect(mid.dx, closeTo((from.dx + target(t).dx) / 2, 1));
          expect(t.getCenter(src), from);
          expect(
            (t.getBottomRight(card) - t.getTopLeft(card)).dx,
            closeTo(t.getSize(src).width * 1.4, 1),
          );
        }
        await t.pumpAndSettle();
        expect(moving, findsNothing);
        expect(t.getCenter(card).dx, closeTo(target(t).dx, .5));
        expect(t.getCenter(src), from);
        expect(m.schedule.courses.first.weeks, {1, 3});
        await close(t);
      },
    );
  }

  testWidgets(
    'dismiss, repeat paste and clear the clipboard on a timetable switch',
    (t) async {
      final m = await open(t);
      await copy(t);
      await paste(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(m.schedule.courses, hasLength(1));
      for (final day in [5, 3]) {
        await paste(t, day: day);
        await t.tap(find.text('全部周'));
        await t.pumpAndSettle();
        expect(m.schedule.courses.last.weeks, {1, 3});
        expect(m.schedule.courses.last.day, day);
      }
      expect(m.schedule.courses, hasLength(3));
      final point = target(t, 7);
      final next = Schedule(start: monday, name: '第二张课表');
      m.library.schedules.add(next);
      m.select(next);
      await t.pumpAndSettle();
      await t.longPressAt(point);
      await t.pumpAndSettle();
      expect(find.byTooltip('粘贴'), findsNothing);
      expect(t.getSize(bar), const Size(70, 57));
      expect(t.getTopRight(bar).dx, closeTo(356, .01));
      await action(t, '添加');
      expect(find.text('添加课程'), findsWidgets);
      await close(t);
    },
  );

  for (final timeline in [true, false]) {
    testWidgets('no section copy for timeline=$timeline or clock-time class', (
      t,
    ) async {
      await open(t, timeline: timeline, custom: !timeline);
      await hold(t);
      expect(find.byTooltip('复制课程'), findsNothing);
      expect(find.byTooltip('编辑'), findsOneWidget);
      expect(t.getSize(bar), const Size(128, 57));
      await close(t);
    });
  }

  testWidgets(
    'delete defaults to this week, and cancel discards the all weeks choice',
    (t) async {
      final m = await open(t);
      await hold(t);
      await action(t, '删除');
      expect(find.text('删除本周课程'), findsOneWidget);
      await t.tap(find.text('删除全部周'));
      await t.pumpAndSettle();
      expect(find.text('删除课程'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(m.schedule.courses.single.weeks, {1, 3});
      await hold(t);
      await action(t, '删除');
      expect(find.text('删除本周课程'), findsOneWidget);
      await t.tap(find.text('删除'));
      await t.pumpAndSettle();
      expect(m.schedule.courses.single.weeks, {3});
      expect(m.schedule.courses.single.weekNotes, {3: '报告'});
      expect(src, findsNothing);
      await close(t);
    },
  );

  testWidgets('a gray preview cannot open a quick action or start a drag', (
    t,
  ) async {
    final m = await open(t);
    final point = t.getCenter(src);
    m.schedule.courses[0] = m.schedule.courses.first.copy(weeks: [3]);
    m.changed();
    await t.pumpAndSettle();
    await t.longPressAt(point);
    await t.pumpAndSettle();
    expect(bar, findsNothing);
    expect(src, findsNothing);
    await close(t);
  });
}
