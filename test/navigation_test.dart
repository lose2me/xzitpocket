import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/day_pager.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/week_pager.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/ui/home_motion.dart';
import 'package:xzitpocket/ui/kit.dart';

import 'support.dart';

// Widget tests have no raster thread. Control the engine's completion signal
// separately from pump(), which only finishes the framework's frame.
class _NavigationBinding extends AutomatedTestWidgetsFlutterBinding {
  Completer<void>? raster;

  @override
  Future<void> get waitUntilFirstFrameRasterized =>
      raster?.future ?? endOfFrame;
}

void main() {
  final binding = _NavigationBinding();
  setUpAll(() async {
    await Strings.load();
  });
  Finder page(int index) => find.byKey(ValueKey('home-page-$index'));
  final pill = find.byKey(const ValueKey('nav-selection'));

  testWidgets('phone navigation clears the gesture area and system buttons', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    final bar = find.byKey(const ValueKey('phone-navigation'));
    for (final (inset, expected) in [
      (0.0, 22.0),
      (16.0, 22.0),
      (34.0, 36.0),
      (48.0, 50.0),
    ]) {
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      await show(t, m, const Home());
      await t.pumpAndSettle();
      expect(780 - t.getBottomLeft(bar).dy, expected);
    }
    await close(t);
  });

  testWidgets(
    'first raster warms the hidden tab and split screens show both immediately',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      addTearDown(m.dispose);
      addTearDown(() => binding.raster = null);
      final day = find.byType(DayPager, skipOffstage: false);
      final week = find.byType(WeekPager, skipOffstage: false);
      for (final tab in [0, 1]) {
        final raster = binding.raster = Completer<void>();
        m.prefs['tab'] = tab;
        await t.pumpWidget(NexioApp(model: m));
        await t.pump();
        expect(day, tab == 0 ? findsOneWidget : findsNothing);
        expect(week, tab == 1 ? findsOneWidget : findsNothing);
        raster.complete();
        await t.idle();
        await t.pump();
        expect(day, findsOneWidget);
        expect(week, findsOneWidget);
        await close(t);
      }
      binding.raster = Completer<void>();
      t.view.physicalSize = const Size(1280, 800);
      await t.pumpWidget(NexioApp(model: m));
      expect(find.byType(DayPager), findsOneWidget);
      expect(find.byType(WeekPager), findsOneWidget);
      await close(t);
    },
  );

  testWidgets('a tab selected before the raster signal stays mounted', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final m = fixture();
    addTearDown(m.dispose);
    final raster = binding.raster = Completer<void>();
    addTearDown(() => binding.raster = null);
    await t.pumpWidget(NexioApp(model: m));
    await t.tap(find.text('今日'));
    await t.pumpAndSettle();
    final day = find.byType(DayPager, skipOffstage: false);
    final state = t.state(day);
    await t.tap(find.text('课程表'));
    await t.pumpAndSettle();
    expect(t.state(day), same(state));
    raster.complete();
    await t.pumpAndSettle();
    expect(t.state(day), same(state));
    await close(t);
  });

  testWidgets('phone slides both pages, titles and pill on the same clock', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final model = fixture();
    await show(t, model, const Home());
    await t.drag(weekPages, const Offset(-300, 0));
    await t.pumpAndSettle();
    final start = t.getCenter(pill);
    expect(find.text('第2周'), findsOneWidget);
    await t.tap(find.text('今日'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    final middle = t.getCenter(pill);
    final weekLeft = t.getTopLeft(page(1)).dx;
    expect(weekLeft, inExclusiveRange(0, 360));
    expect(t.getTopRight(page(0)).dx, closeTo(weekLeft, .01));
    expect(t.getCenter(find.text('第2周')).dx, greaterThan(180));
    expect(middle.dx, lessThan(start.dx));
    await t.pumpAndSettle();
    final end = t.getCenter(pill);
    expect(end.dx, lessThan(middle.dx));
    expect(
      (middle.dx - start.dx) / (end.dx - start.dx),
      closeTo(weekLeft / 360, .001),
    );
    expect(page(1), findsNothing);
    expect(t.getTopLeft(page(0)).dx, 0);
    await t.tap(find.text('课程表'));
    await t.pumpAndSettle();
    expect(find.text('第2周'), findsOneWidget);
    expect(t.getCenter(pill), start);
    await close(t);
    model.dispose();
  });

  testWidgets(
    'tab taps reuse both pagers while agenda edits still reach the offstage day',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const Home());
      Widget pane(Type type) =>
          t.widget(find.byType(type, skipOffstage: false));
      final week = pane(WeekPager), day = pane(DayPager);
      for (final title in ['今日', '课程表']) {
        await t.tap(find.text(title));
        await t.pumpAndSettle();
        expect(pane(WeekPager), same(week));
        expect(pane(DayPager), same(day));
      }
      m.library.agenda.add(
        Agenda(title: '晨会', date: monday.date, span: const Span(410, 430)),
      );
      m.changed();
      await t.pumpAndSettle();
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      expect(find.text('晨会'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    '#140 crossing the midpoint reuses the outgoing week and still receives edits',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const Home());
      final first = find.byWidgetPredicate(
        (w) => w is WeekBoard && w.week == 1,
      );
      final outgoing = t.widget<WeekBoard>(first);
      final drag = await t.startGesture(t.getCenter(weekPages));
      await drag.moveBy(const Offset(-35, 0));
      await t.pump();
      await drag.moveBy(const Offset(-212, 0));
      await t.pump();
      expect(find.text('第2周'), findsOneWidget);
      expect(t.widget<WeekBoard>(first), same(outgoing));
      await drag.up();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('回到本周'));
      await t.pumpAndSettle();
      expect(t.widget<WeekBoard>(first), same(outgoing));
      model.upsert(model.schedule.courses.last.copy(name: '阅读课'));
      await t.pumpAndSettle();
      expect(find.text('阅读课'), findsWidgets);
      model.style['timeline'] = true;
      model.changed(sync: false);
      await t.pumpAndSettle();
      expect(t.widget<WeekBoard>(first).viewport.timeline, isTrue);
      await close(t);
    },
  );

  testWidgets('fast reverse continues from the current page offset', (t) async {
    setup(t, const Size(390, 844));
    final model = fixture();
    await show(t, model, const Home());
    await t.tap(find.text('今日'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    final offset = t.getTopLeft(page(1)).dx;
    await t.tap(find.text('课程表'));
    await t.pump();
    expect(t.getTopLeft(page(1)).dx, closeTo(offset, .01));
    await t.pump(const Duration(milliseconds: 45));
    expect(t.getTopLeft(page(1)).dx, inExclusiveRange(0, offset));
    await t.pumpAndSettle();
    expect(page(0), findsNothing);
    expect(t.getTopLeft(page(1)).dx, 0);
    await close(t);
    model.dispose();
  });

  testWidgets(
    'swiping the phone header moves both the bar and pane even on top of an icon',
    (t) async {
      setup(t, const Size(360, 780));
      final model = fixture();
      await show(t, model, const Home());
      final start = t.getCenter(pill).dx;
      final drag = await t.startGesture(const Offset(90, 25));
      await drag.moveBy(const Offset(90, 0));
      await t.pump();
      expect(t.getTopLeft(page(1)).dx, closeTo(90, .01));
      expect(t.getCenter(pill).dx, lessThan(start));
      await drag.moveBy(const Offset(115, 0));
      await t.pump(const Duration(milliseconds: 260));
      await drag.up();
      await t.pumpAndSettle();
      expect(page(1), findsNothing);
      await t.dragFrom(const Offset(322, 25), const Offset(-260, 0));
      await t.pumpAndSettle();
      expect(page(0), findsNothing);
      expect(find.text('切换视图'), findsNothing);
      expect(t.getCenter(pill).dx, closeTo(start, .01));
      await close(t);
      model.dispose();
    },
  );
  testWidgets('cancel and short drag snap back while a short fling advances', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final model = fixture();
    await show(t, model, const Home());
    final gesture = await t.startGesture(const Offset(50, 25));
    await gesture.moveBy(const Offset(266, 1));
    await t.pump();
    await gesture.cancel();
    await t.pumpAndSettle();
    expect(page(0), findsNothing);
    await t.timedDragFrom(
      const Offset(110, 25),
      const Offset(70, 0),
      const Duration(milliseconds: 800),
    );
    await t.pumpAndSettle();
    expect(page(0), findsNothing);
    await t.flingFrom(const Offset(100, 25), const Offset(110, 0), 1300);
    await t.pumpAndSettle();
    expect(page(1), findsNothing);
    await close(t);
    model.dispose();
  });
  for (final timeline in [false, true]) {
    testWidgets(
      '#140 returns to the same assistant and running progress bar (timeline=$timeline)',
      (t) async {
        setup(t, const Size(360, 780));
        final model = fixture()..prefs['tab'] = 0;
        model.style['dayTimeline'] = timeline;
        model.schedule.courses[0] = model.schedule.courses.first.copy(
          custom: const Span(500, 560),
        );
        addTearDown(model.dispose);
        await show(t, model, const Home());
        await t.pumpAndSettle();
        final progress = find.byType(NexioProgressBar).first;
        final state = t.state(progress);
        expect(t.widget<NexioProgressBar>(progress).progress, isNotNull);
        await t.dragFrom(const Offset(310, 525), const Offset(-290, 0));
        await finishDaySwipe(t);
        expect(find.text('12月22日 周二'), findsOneWidget);
        expect(find.byType(NexioProgressBar), findsNothing);
        await t.tap(find.text('今'));
        await t.pumpAndSettle();
        expect(t.state(progress), same(state));
        await close(t);
      },
    );
    testWidgets(
      'date pager tracks slow drags and returns to today without moving the tab (timeline=$timeline)',
      (t) async {
        setup(t, const Size(390, 844));
        final model = fixture()..prefs['tab'] = 0;
        model.style['dayTimeline'] = timeline;
        addTearDown(model.dispose);
        await show(t, model, const Home());
        final start = t.getCenter(pill);
        final current = find.byKey(const ValueKey('2026-12-21'));
        final next = find.byKey(const ValueKey('2026-12-22'));
        final drag = await t.startGesture(const Offset(350, 580));
        await drag.moveBy(const Offset(-105, 0));
        await t.pump();
        expect(t.getTopLeft(current).dx, closeTo(-105, 1));
        expect(t.getTopLeft(next).dx, closeTo(285, 1));
        expect(t.getCenter(pill), start);
        await drag.moveBy(const Offset(-145, 0));
        await t.pump(const Duration(milliseconds: 460));
        await drag.up();
        await finishDaySwipe(t);
        expect(current, findsNothing);
        expect(next, findsOneWidget);
        expect(find.text('12月22日 周二'), findsOneWidget);
        expect(find.text('早读'), findsWidgets);
        expect(t.getCenter(pill), start);
        await t.tap(find.text('今日'));
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 115));
        expect(t.getTopLeft(current).dx, inExclusiveRange(-390, 0));
        await t.pumpAndSettle();
        expect(find.text('12月21日 周一'), findsOneWidget);
        expect(next, findsNothing);
        await close(t);
      },
    );
  }

  for (final timeline in [false, true]) {
    testWidgets(
      'a short neighbouring day keeps the previous vertical position (timeline=$timeline)',
      (t) async {
        setup(t, const Size(360, 740));
        final m = fixture()..prefs['tab'] = 0;
        addTearDown(m.dispose);
        m.style['dayTimeline'] = timeline;
        m.library.agenda.addAll([
          for (final date in [monday.date, monday.date.addDays(2)])
            for (int i = 0; i < 12; i++)
              Agenda(
                title: 'Study $i',
                date: date,
                span: Span(660 + i * 50, 698 + i * 50),
              ),
        ]);
        await show(t, m, const Home());
        await t.pumpAndSettle();
        ScrollPosition current() {
          final day = find.byKey(const ValueKey('day-pages'));
          final scroll = find.descendant(
            of: day,
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          );
          return scroll
              .evaluate()
              .map((e) => (e as StatefulElement).state as ScrollableState)
              .map((s) => s.position)
              .reduce((a, b) => a.maxScrollExtent > b.maxScrollExtent ? a : b);
        }

        Future<void> swipe(double dx) async {
          await t.dragFrom(const Offset(184, 512), Offset(dx, 0));
          await finishDaySwipe(t);
        }

        final start = current().pixels;
        await t.timedDragFrom(
          const Offset(117, 636),
          const Offset(0, -295),
          const Duration(milliseconds: 720),
        );
        await t.pumpAndSettle();
        final saved = current().pixels;
        expect(saved, greaterThan(start + 200));
        await swipe(-290);
        expect(find.text('12月22日 周二'), findsOneWidget);
        if (timeline) {
          expect(current().pixels, closeTo(saved, .1));
        } else {
          expect(current().pixels, lessThan(saved));
        }
        await swipe(-290);
        expect(find.text('12月23日 周三'), findsOneWidget);
        expect(current().pixels, closeTo(saved, .1));
        // The retained "today" page also follows later manual changes.
        final changed = saved - 120;
        current().jumpTo(changed);
        await t.pumpAndSettle();
        expect(current().pixels, closeTo(changed, .1));
        await swipe(290);
        await swipe(290);
        expect(current().pixels, closeTo(changed, .1));
        await close(t);
      },
    );
  }

  testWidgets(
    'two fingers resize the hour ruler without paging to a different day',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture()..prefs['tab'] = 0;
      model.style['dayTimeline'] = true;
      addTearDown(model.dispose);
      await show(t, model, const Home());
      final first = await t.startGesture(const Offset(40, 530));
      final second = await t.startGesture(const Offset(130, 660));
      await t.pump();
      await second.moveBy(const Offset(242, 45));
      await t.pump();
      await second.up();
      await first.up();
      await t.pumpAndSettle();
      expect(find.text('12月21日 周一'), findsOneWidget);
      expect(model.style.real('dayHourHeight'), greaterThan(72));
      await close(t);
    },
  );

  testWidgets(
    'both pages retain their selected day or week as the screen widens and narrows',
    (t) async {
      setup(t, const Size(360, 780));
      final model = fixture()..prefs['tab'] = 0;
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.dragFrom(const Offset(300, 536), const Offset(-261, 0));
      await finishDaySwipe(t);
      for (final width in [1150.0, 710.0, 360.0]) {
        t.view.physicalSize = Size(width, 780);
        await finishDaySwipe(t);
        expect(find.text('12月22日 周二'), findsOneWidget);
        expect(find.byKey(const ValueKey('2026-12-22')), findsOneWidget);
        if (width > 1050) {
          await t.drag(weekPages, const Offset(-450, 0));
          await finishDaySwipe(t);
          expect(find.text('第2周'), findsOneWidget);
        }
      }
      await t.tap(find.text('课程表'));
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets('tablet headers do not intercept horizontal drags', (t) async {
    setup(t, const Size(820, 1180));
    final model = fixture();
    await show(t, model, const Home());
    await t.dragFrom(const Offset(40, 24), const Offset(655, 0));
    await t.pumpAndSettle();
    expect(page(0), findsNothing);
    await close(t);
    model.dispose();
  });

  testWidgets('rail crossfades and animates its selection vertically', (
    t,
  ) async {
    setup(t, const Size(820, 1180));
    final model = fixture();
    await show(t, model, const Home());
    final y = t.getCenter(pill).dy;
    await t.tap(find.bySemanticsLabel('今日'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 115));
    final yMid = t.getCenter(pill).dy;
    expect(yMid, lessThan(y));
    final panes = t.widgetList<HomePane>(find.byType(HomePane));
    expect(panes.length, 2);
    for (final i in [0, 1]) {
      final opacity = t.widget<Opacity>(
        find.ancestor(of: page(i), matching: find.byType(Opacity)).first,
      );
      expect(opacity.opacity, inExclusiveRange(0, 1));
    }
    await t.pumpAndSettle();
    expect(t.getCenter(pill).dy, lessThan(yMid));
    expect(page(1), findsNothing);
    await close(t);
    model.dispose();
  });

  testWidgets('reduce motion takes effect at once', (t) async {
    setup(t, const Size(360, 780));
    final model = fixture();
    await show(
      t,
      model,
      const MediaQuery(
        data: MediaQueryData(size: Size(360, 780), disableAnimations: true),
        child: Home(),
      ),
    );
    await t.tap(find.text('今日'));
    await t.pump();
    expect(page(1), findsNothing);
    expect(t.getTopLeft(page(0)).dx, 0);
    await close(t);
    model.dispose();
  });

  testWidgets('split view keeps both panes and a usable timetable width', (
    t,
  ) async {
    setup(t, const Size(1150, 780));
    final model = fixture();
    await show(t, model, const Home());
    for (final tab in ['今日', '课程表']) {
      await t.tap(find.bySemanticsLabel(tab));
      await t.pumpAndSettle();
      expect(
        t.getTopRight(page(0)).dx,
        lessThanOrEqualTo(t.getTopLeft(page(1)).dx),
      );
      expect(t.getSize(page(1)).width, greaterThan(600));
      expect(weekPages, findsOneWidget);
    }
    await close(t);
    model.dispose();
  });
  for (final width in [390.0, 820.0]) {
    testWidgets(
      'navigation survives the weekly drag overlay and a delayed frame at $width',
      (t) async {
        setup(t, Size(width, 880));
        final model = fixture();
        addTearDown(model.dispose);
        await show(t, model, const Home());
        final nav = find.byType(NexioBar);
        final bar = t.element(nav);
        final capsule = t.element(pill);
        final indicator = t.renderObject<RenderBox>(pill);
        final clock = t.widget<NexioBar>(nav).position!;
        final hints = find.byKey(const ValueKey('weekly-drag-hints'));
        for (final target in [0, 1]) {
          final start = t.getCenter(pill);
          final label = target == 0 ? '今日' : '课程表';
          await t.tap(
            find.descendant(of: nav, matching: find.bySemanticsLabel(label)),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 155));
          expect(t.element(nav), same(bar));
          expect(t.element(pill), same(capsule));
          expect(indicator.attached, isTrue);
          expect(t.renderObject<RenderBox>(pill), same(indicator));
          expect(clock.value, inExclusiveRange(.01, .99));
          final mid = indicator.localToGlobal(
            indicator.size.center(Offset.zero),
          );
          expect((mid - start).distance, greaterThan(2));
          if (width < 500) {
            expect(
              t.getTopLeft(page(1)).dx,
              closeTo(width * (1 - clock.value), .1),
            );
          }
          await t.pumpAndSettle();
          expect(clock.value, target);
          expect((t.getCenter(pill) - mid).distance, greaterThan(.5));
          expect(hints, target == 1 ? findsOneWidget : findsNothing);
        }
        await close(t);
      },
    );
  }
}
