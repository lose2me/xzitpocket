import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/ai.dart';
import 'package:xzitpocket/ui/mcp.dart';
import 'package:xzitpocket/ui/routines.dart';
import 'package:xzitpocket/ui/day_pager.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/today.dart';
import 'support.dart';
import 'support_ai.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  const book = [
    DisplayFeature(
      bounds: Rect.fromLTWH(345, 0, 30, 730),
      type: DisplayFeatureType.hinge,
      state: DisplayFeatureState.postureFlat,
    ),
  ];
  testWidgets(
    'pushed settings stay in the right pane across folds and pop before the list',
    (t) async {
      setup(t, const Size(1060, 830));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const SettingsPage());
      await t.tap(find.text('AI 功能').hitTestable());
      await t.pumpAndSettle();
      final row = find.text('MCP 服务');
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      final editor = find.byType(McpPage);
      final field = find.descendant(
        of: editor,
        matching: find.byWidgetPredicate(
          (w) => w is EntryField && w.label == 'Token',
        ),
      );
      final input = t.widget<EntryField>(field).controller;
      input.text = 'local-draft';
      for (final (width, left) in [
        (1060.0, 403.8),
        (390.0, 0.0),
        (780.0, 375.0),
        (1060.0, 403.8),
      ]) {
        t.view.physicalSize = Size(width, 730);
        await show(
          t,
          m,
          const SettingsPage(),
          features: width == 780 ? book : const [],
        );
        await t.pumpAndSettle();
        expect(t.getTopLeft(editor).dx, closeTo(left, .5));
        expect(t.getTopLeft(field).dx, greaterThan(left));
        expect(t.getTopRight(field).dx, lessThanOrEqualTo(width));
        expect(t.widget<EntryField>(field).controller, same(input));
        expect(input.text, 'local-draft');
        expect(
          find.byType(NexioSearch).hitTestable(),
          left > 0 ? findsOneWidget : findsNothing,
        );
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(editor, findsNothing);
      expect(find.byType(AiPage), findsOneWidget);
      await close(t);
    },
  );

  testWidgets('selecting another category clears a nested settings stack', (
    t,
  ) async {
    setup(t, const Size(1100, 850));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const SettingsPage());
    await t.tap(find.text('上课时间'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byType(RoutinesPage)).dx, greaterThan(400));
    await t.tap(find.text('AI 功能').hitTestable());
    await t.pumpAndSettle();
    expect(find.byType(AiPage), findsOneWidget);
    expect(find.byType(RoutinesPage, skipOffstage: false), findsNothing);
    await t.tap(find.text('课表管理').hitTestable());
    await t.pumpAndSettle();
    expect(find.byType(ScheduleSettings), findsOneWidget);
    expect(find.byType(RoutinesPage, skipOffstage: false), findsNothing);
    await close(t);
  });

  for (final start in [Size(1024, 730), Size(390, 730)]) {
    testWidgets(
      'settings preserves the same editor and draft from $start across a fold and back',
      (t) async {
        setup(t, start);
        final m = fixture();
        await show(t, m, const SettingsPage());
        final field = await openCustomModel(t);
        await t.enterText(field, 'local-draft');
        await t.pumpAndSettle();
        final controller = t.widget<TextField>(field).controller;
        for (final width in [1024.0, 780.0, 360.0]) {
          t.view.physicalSize = Size(width, 730);
          await show(
            t,
            m,
            const SettingsPage(),
            features: width == 780 ? book : [],
          );
          await t.pumpAndSettle();
          expect(t.widget<TextField>(field).controller, same(controller));
          expect(controller?.text, 'local-draft');
          if (width == 780) {
            final rect = t.getRect(
              find.byKey(const ValueKey('settings-content')),
            );
            expect(rect.left, 375);
            expect(t.getTopRight(find.byType(NexioSearch)).dx, lessThan(345));
          }
        }
        await t.tap(find.byTooltip('返回'));
        await t.pumpAndSettle();
        expect(find.byType(NexioSearch), findsOneWidget);
        expect(field, findsNothing);
        await close(t);
        m.dispose();
      },
    );
  }
  testWidgets(
    'a horizontal hinge does not run across fields in a single page',
    (t) async {
      setup(t, const Size(720, 1000));
      final m = fixture();
      await show(
        t,
        m,
        const ScheduleSettings(),
        features: const [
          DisplayFeature(
            bounds: Rect.fromLTWH(0, 410, 720, 28),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
      );
      expect(t.getTopLeft(find.text('开始上课日期')).dy, greaterThan(438));
      await close(t);
      m.dispose();
    },
  );
  for (final size in const [
    Size(1560 / 2, 720 / 2),
    Size(800, 1280),
    Size(1280, 800),
  ]) {
    testWidgets(
      'return control stays in rail and week changes do not move the tabs, $size',
      (t) async {
        setup(t, size);
        final model = fixture();
        await show(t, model, const Home());
        final anchor = t.getCenter(find.byTooltip('课程表').last);
        await t.drag(weekPages, Offset(-size.width * .64, 0));
        await t.pumpAndSettle();
        expect(t.getCenter(find.byTooltip('课程表').last), anchor);
        expect(t.getCenter(find.byTooltip('回到本周')).dx, lessThan(80));
        await t.tap(find.byTooltip('回到本周'));
        await t.pumpAndSettle();
        expect(find.text('第1周'), findsOneWidget);
        await close(t);
        model.dispose();
      },
    );
  }
  for (final width in [672.0, 712.0, 800.0]) {
    testWidgets(
      'portrait Today shares the row and starts at midnight at $width dp',
      (t) async {
        setup(t, Size(width, 1280));
        final time = monday.date.at(325);
        final m = AppModel(persistent: false, clock: () => time)
          ..style['dayTimeline'] = true;
        addTearDown(m.dispose);
        await show(
          t,
          m,
          TodayBody(date: monday.date, now: time, barHeight: 104, bottom: 20),
        );
        final view = find.byKey(const ValueKey('day-timeline'));
        final box = t.getRect(view);
        final title = find.byKey(const ValueKey('briefing-title'));
        expect(box.left, width / 2 + 12);
        expect(t.getRect(title).right, lessThan(box.left));
        expect(
          t.getCenter(find.text('05:25')).dy,
          closeTo(box.top + 325 * 72 / 60, .5),
        );
        expect(t.widget<SingleChildScrollView>(view).controller!.offset, 0);
      },
    );
  }
  testWidgets(
    'only manual timeline offsets survive a resize across the sidebar breakpoint',
    (t) async {
      setup(t, const Size(640, 850));
      final time = monday.date.at(325);
      final m = AppModel(persistent: false, clock: () => time)
        ..style['dayTimeline'] = true;
      addTearDown(m.dispose);
      final position = DayPosition();
      await show(
        t,
        m,
        TodayBody(
          date: monday.date,
          now: time,
          barHeight: 104,
          bottom: 20,
          position: position,
        ),
      );
      final view = find.byKey(const ValueKey('day-timeline'));
      ScrollController scroll() =>
          t.widget<SingleChildScrollView>(view).controller!;
      Future<void> resize(double width, double height) async {
        t.view.physicalSize = Size(width, height);
        await t.pumpAndSettle();
      }

      await resize(600, 940);
      expect(position.hour, isNull);
      await resize(712, 1280);
      expect(scroll().offset, 0);
      await t.drag(view, const Offset(0, -280));
      await t.pumpAndSettle();
      final moved = scroll().offset;
      expect(moved, greaterThan(200));
      await resize(640, 850);
      expect(scroll().offset, closeTo(moved, .01));
      await resize(712, 1280);
      expect(scroll().offset, closeTo(moved, .01));
    },
  );
  testWidgets(
    'landscape timeline centers on the same instant with or without a taskbar',
    (t) async {
      setup(t, const Size(1168, 800));
      final time = monday.date.at(325);
      final model = AppModel(persistent: false, clock: () => time)
        ..style['dayTimeline'] = true;
      addTearDown(model.dispose);
      await show(
        t,
        model,
        TodayBody(date: monday.date, now: time, barHeight: 76, bottom: 20),
      );
      final view = find.byKey(const ValueKey('day-timeline'));
      for (final bottom in [0.0, 56.0, 24.0]) {
        t.view.padding = FakeViewPadding(bottom: bottom);
        t.view.viewPadding = FakeViewPadding(bottom: bottom);
        await t.pumpAndSettle();
        expect(
          t.getCenter(find.text('05:25')).dy,
          closeTo(t.getCenter(view).dy, .5),
        );
      }
    },
  );
  for (final minute in [5, 873, 1438]) {
    testWidgets(
      'current time remains visible between summary and navigation at minute $minute',
      (t) async {
        setup(t, const Size(360, 740));
        final time = monday.date.at(minute);
        final m = AppModel(persistent: false, clock: () => time)
          ..style['dayTimeline'] = true;
        await show(t, m, TodayBody(date: monday.date, now: time, bottom: 110));
        await t.pumpAndSettle();
        final marker = find.text(hm(minute));
        final timeline = find.byKey(const ValueKey('day-timeline'));
        final viewport = t.getRect(timeline);
        final scroll = t.widget<SingleChildScrollView>(timeline).controller!;
        final pixels = scroll.offset * t.view.devicePixelRatio;
        expect(pixels, pixels.roundToDouble());
        if (minute == 5) {
          // Midnight is the top limit. Never insert empty hours above it.
          expect(pixels, 0);
          expect(t.getCenter(marker).dy, viewport.top + 8);
        } else {
          expect(
            t.getCenter(marker).dy,
            closeTo(viewport.center.dy, .5 / t.view.devicePixelRatio),
          );
        }
        t.view.physicalSize = const Size(740, 320);
        await t.pumpAndSettle();
        expect(t.getCenter(marker).dx, greaterThan(370));
        expect(t.getCenter(marker).dy, inInclusiveRange(84, 125));
        expect(find.byTooltip('展开'), findsNothing);
        t.view.physicalSize = const Size(640, 320);
        await t.pumpAndSettle();
        expect(t.getCenter(marker).dx, lessThan(60));
        expect(find.byTooltip('展开'), findsOneWidget);
        await t.tap(find.byTooltip('展开'));
        await t.pumpAndSettle();
        expect(find.byTooltip('展开'), findsNothing);
        await close(t);
        m.dispose();
      },
    );
  }
}
