import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/home_motion.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/ui/week_tiles.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(Strings.load);

  Future<AppModel> timetable(WidgetTester t) async {
    final m = AppModel(
      persistent: false,
      clock: () => DateTime(2026, 12, 22, 8),
      preferences: {
        'onboarded': true,
        'language': 0,
        'weather': false,
        'haptic': false,
      },
    );
    addTearDown(m.dispose);
    await t.pumpWidget(NexioApp(model: m));
    await t.pumpAndSettle();
    return m;
  }

  testWidgets('a course enters and leaves the open week on device', (t) async {
    final model = await timetable(t);
    final grid = find.byType(WeekTiles);
    final reduce = MediaQuery.disableAnimationsOf(t.element(grid.first));
    final card = find.descendant(of: grid, matching: find.byType(ScheduleCard));
    final fade = find.descendant(
      of: grid,
      matching: find.ancestor(of: card, matching: find.byType(Opacity)),
    );
    final course = Course(
      id: 'studio',
      name: '素描',
      day: 1,
      weeks: [model.currentWeek],
    );
    expect(card, findsNothing);
    for (final adding in [true, false]) {
      model.schedule.courses = adding ? [course] : [];
      model.changed(sync: false);
      await t.pump();
      final intermediate = <double>{};
      if (!reduce) {
        for (var frame = 0; frame < 32 && fade.evaluate().isNotEmpty; frame++) {
          final opacity = t.widget<Opacity>(fade).opacity;
          if (adding && opacity == 1) break;
          if (opacity > 0 && opacity < 1) intermediate.add(opacity);
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(intermediate, isNotEmpty, reason: 'Missing course transition');
      }
      expect(card, adding ? findsOneWidget : findsNothing);
    }
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'view controls ignore a cancellation and switch only on release',
    (t) async {
      final model = await timetable(t);
      final menu = find.byType(NexioMorphMenu).hitTestable();
      if (menu.evaluate().isEmpty) {
        final button = find.descendant(
          of: find.byKey(const ValueKey('home-page-1')),
          matching: find.byWidgetPredicate(
            (w) => w is NexioPress && w.label == '时间轴视图',
          ),
        );
        final gesture = await t.startGesture(t.getCenter(button));
        await gesture.cancel();
        await t.pumpAndSettle();
        expect(model.style.flag('timeline'), isFalse);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(model.style.flag('timeline'), isTrue);
        expect(model.style.flag('dayTimeline'), isFalse);
        await t.pumpWidget(const SizedBox.shrink());
        return;
      }
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(find.text('切换视图'));
      await t.pumpAndSettle();
      final week = find.text('周视图').hitTestable().last;
      final timeline = find.text('时间轴视图');
      for (final cancelled in [true, false]) {
        final slide = await t.startGesture(t.getCenter(week));
        await slide.moveTo(t.getCenter(timeline));
        await t.pump(const Duration(milliseconds: 85));
        expect(model.style.flag('timeline'), isFalse);
        if (cancelled) {
          await slide.cancel();
        } else {
          await slide.up();
        }
        await t.pumpAndSettle();
        expect(model.style.flag('timeline'), !cancelled);
        expect(model.style.flag('dayTimeline'), isFalse);
        expect(timeline, cancelled ? findsOneWidget : findsNothing);
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'navigation renders intermediate selection and page positions on device',
    (t) async {
      await timetable(t);
      final bar = find.byType(NexioBar);
      final indicator = find.byKey(const ValueKey('nav-selection'));
      final reduce = MediaQuery.disableAnimationsOf(t.element(bar));
      final pager = t.widget<HomeMotion>(find.byType(HomeMotion));
      final clock = t.widget<NexioBar>(bar).position!;
      // The solstice illustration animates indefinitely. Only the tab
      // transition needs to settle, including after a rapid reversal.
      Future<void> finishTab(int target) async {
        await t.pump();
        for (var i = 0; i < 80 && clock.value != target; i++) {
          await t.pump(const Duration(milliseconds: 24));
        }
        expect(clock.value, target);
      }

      expect(clock.value, 1);
      final start = t.getCenter(indicator);
      for (final target in [0, 1]) {
        final samples = <Offset>[];
        final offsets = <double>[];
        final before = t.getCenter(indicator);
        // Read from the live render objects. WidgetTester lookup is guarded
        // while a pump is in progress, including in post-frame callbacks.
        final pill = t.renderObject<RenderBox>(indicator);
        final pane = t.renderObject<RenderBox>(
          find.byKey(const ValueKey('home-page-1'), skipOffstage: false),
        );
        void collect() {
          if (clock.value <= 0 || clock.value >= 1) return;
          t.binding.addPostFrameCallback((_) {
            if (pill.attached) {
              samples.add(pill.localToGlobal(pill.size.center(Offset.zero)));
            }
            if (!pager.wide && pane.attached) {
              offsets.add(pane.localToGlobal(Offset.zero).dx);
            }
          });
        }

        clock.addListener(collect);
        try {
          await t.tap(
            find.descendant(
              of: bar,
              matching: find.bySemanticsLabel(target == 0 ? '今日' : '课程表'),
            ),
          );
          await finishTab(target);
        } finally {
          clock.removeListener(collect);
        }
        final after = t.getCenter(indicator);
        expect(
          pill.attached,
          isTrue,
          reason: 'The navigation bar was replaced',
        );
        expect(t.renderObject<RenderBox>(indicator), same(pill));
        expect((after - before).distance, greaterThan(25));
        if (!reduce) {
          expect(
            samples.any(
              (p) => (p - before).distance > .1 && (p - after).distance > .1,
            ),
            isTrue,
            reason: 'The selection jumped directly between tabs',
          );
          if (!pager.wide) {
            expect(
              offsets.toSet().length,
              greaterThan(1),
              reason: 'The timetable did not slide',
            );
          }
        }
      }
      expect((t.getCenter(indicator) - start).distance, lessThan(.1));
      // Rapid reversals should settle on the last tab without leaving the
      // indicator on the other page (upstream #52).
      for (final name in ['今日', '课程表', '今日', '课程表']) {
        await t.tap(
          find.descendant(of: bar, matching: find.bySemanticsLabel(name)),
        );
        await t.pump(const Duration(milliseconds: 46));
      }
      await finishTab(1);
      expect(t.widget<HomeMotion>(find.byType(HomeMotion)).tab, 1);
      expect((t.getCenter(indicator) - start).distance, lessThan(.1));
      if (!pager.wide) {
        final active = t.getRect(find.byKey(const ValueKey('home-page-1')));
        expect(active.overlaps(t.getRect(find.byType(HomeMotion))), isTrue);
        expect(
          find.byKey(const ValueKey('home-page-0')).hitTestable(),
          findsNothing,
        );
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
