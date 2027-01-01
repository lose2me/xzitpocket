import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/timeline_axis.dart';
import 'package:xzitpocket/ui/week_labels.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  Finder day(String label) =>
      find.descendant(of: weekdayRow, matching: find.text(label));

  testWidgets('large dates keep the gutter and stay on the week at 320 dp', (
    t,
  ) async {
    setup(t, const Size(320, 680));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const Home(), scale: 1.35);
    final monday = day('12/21');
    final tuesday = day('12/22');
    final gap = t.getTopLeft(tuesday).dx - t.getTopRight(monday).dx;
    expect(gap, greaterThanOrEqualTo(5.99));
    await t.tapAt(t.getCenter(tuesday));
    await t.pumpAndSettle();
    expect(find.text('第1周'), findsOneWidget);
    expect(weekdayRow, findsOneWidget);
    expect(find.text('12月22日 周二'), findsNothing);
    await close(t);
  });

  testWidgets('a split week keeps the whole date column linked to its day', (
    t,
  ) async {
    setup(t, const Size(1280, 800));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const Home());
    final tuesday = day('12/22');
    final step = t.getCenter(tuesday).dx - t.getCenter(day('12/21')).dx;
    await t.tapAt(t.getCenter(tuesday) - Offset(step / 2 - 1, 0));
    await finishDaySwipe(t);
    expect(weekdayRow, findsOneWidget);
    expect(find.text('12月22日 周二'), findsOneWidget);
    await close(t);
  });

  testWidgets('the clock stays in the teaching week when weekends are hidden', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final model = AppModel(
      clock: () => monday.add(const Duration(days: 5)),
      persistent: false,
      preferences: {'onboarded': true, 'weather': false},
    );
    addTearDown(model.dispose);
    model.schedule
      ..start = monday.date
      ..smartWeekend = true;
    model.style['timeline'] = true;
    await show(t, model, const Home());
    final clock = find.descendant(
      of: find.byType(TimelineNow),
      matching: find.text('09:00'),
    );
    expect(find.text('第2周'), findsOneWidget);
    expect(clock, findsNothing);
    await t.drag(weekPages, const Offset(260, 0));
    await t.pumpAndSettle();
    expect(find.text('第1周'), findsOneWidget);
    expect(day('周六'), findsNothing);
    expect(clock, findsOneWidget);
    await close(t);
  });

  testWidgets('the time rule fills its pane on whole physical pixels', (
    t,
  ) async {
    setup(t, const Size(720, 1560));
    t.view.devicePixelRatio = 2;
    final model = fixture();
    addTearDown(model.dispose);
    await show(
      t,
      model,
      const Stack(
        children: [TimelineNow(visible: true, rail: 36, minute: 325, y: 390)],
      ),
    );
    final rule = find.descendant(
      of: find.byType(TimelineNow),
      matching: find.byType(ColoredBox),
    );
    expect(t.getRect(rule), const Rect.fromLTRB(36, 389.5, 360, 391));
    await close(t);
  });

  testWidgets('the clock reverses its fade and respects reduced motion', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final model = fixture();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    addTearDown(model.dispose);
    await show(
      t,
      model,
      ValueListenableBuilder(
        valueListenable: visible,
        builder: (_, showClock, _) => Stack(
          children: [
            TimelineNow(visible: showClock, rail: 36, minute: 515, y: 360),
          ],
        ),
      ),
    );
    double alpha() => t
        .widget<Opacity>(
          find.descendant(
            of: find.byType(TimelineNow),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    expect(alpha(), 1);
    visible.value = false;
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    final midpoint = alpha();
    expect(midpoint, inExclusiveRange(0, 1));
    visible.value = true;
    await t.pump();
    expect(alpha(), closeTo(midpoint, .001));
    await t.pumpAndSettle();
    expect(alpha(), 1);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pump();
    visible.value = false;
    await t.pump();
    expect(find.text('08:35'), findsNothing);
    visible.value = true;
    await t.pump();
    expect(alpha(), 1);
    await close(t);
  });

  testWidgets(
    'dates stay in the header and dragging them changes tabs, not weeks',
    (t) async {
      setup(t, const Size(360, 780));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const Home());
      final wed = day('周三');
      final cell = t.getCenter(wed);
      expect(cell.dx, closeTo(151, .01));
      final selected = t.widget<Text>(day('周一'));
      expect(selected.style?.fontSize, 13);
      expect(selected.style?.fontWeight, FontWeight.w700);
      final next = t.widget<Text>(day('12/22'));
      expect(next.style?.fontSize, 11);
      expect(next.style?.color?.a, closeTo(.4, .001));
      final drag = await t.startGesture(t.getCenter(weekPages));
      await drag.moveBy(const Offset(-110, 0));
      await t.pump();
      expect(t.getCenter(wed), cell);
      await drag.moveBy(const Offset(-150, 0));
      await drag.up();
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      expect(day('12/30'), findsOneWidget);
      expect(t.getCenter(wed), cell);
      await t.dragFrom(cell, const Offset(245, 0));
      await t.pumpAndSettle();
      expect(weekdayRow, findsNothing);
      await t.tap(find.text('课程表'));
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      await t.tapAt(cell);
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      expect(day('12/30'), findsOneWidget);
      await close(t);
    },
  );
  for (final width in [360.0, 820.0]) {
    testWidgets(
      'smart weekend keeps exiting dates and can reverse mid-spring at $width',
      (t) async {
        setup(t, Size(width, 870));
        final model = fixture();
        addTearDown(model.dispose);
        model.schedule.smartWeekend = true;
        model.schedule.courses.add(Course(name: '晚读', day: 7, weeks: [1]));
        await show(t, model, const Home());
        final row = t.element(find.byType(WeekdayRow));
        double x() => t.getCenter(day('周五')).dx;
        final initial = x();
        await t.drag(weekPages, Offset(-t.getSize(weekPages).width * .73, 0));
        await t.pump();
        await t.pump(const Duration(milliseconds: 40));
        expect(t.element(find.byType(WeekdayRow)), same(row));
        expect(day('周日'), findsOneWidget);
        final moving = x();
        expect(moving, greaterThan(initial));
        await t.pumpAndSettle();
        expect(day('周六'), findsNothing);
        expect(day('周日'), findsNothing);
        expect(x(), greaterThan(moving));
        model.schedule.smartWeekend = false;
        model.changed();
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(day('周六'), findsOneWidget);
        final mid = x();
        model.schedule.smartWeekend = true;
        model.changed();
        await t.pump();
        expect(x(), closeTo(mid, .05));
        await t.pumpAndSettle();
        expect(day('周六'), findsNothing);
        expect(x(), greaterThan(mid));
        await close(t);
      },
    );
  }
}
