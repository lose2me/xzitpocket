import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/today.dart';
import 'support.dart';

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
  for (final start in [Size(1024, 730), Size(390, 730)]) {
    testWidgets(
      'settings preserves the same editor and draft from $start across a fold and back',
      (t) async {
        setup(t, start);
        final m = fixture();
        await show(t, m, const SettingsPage());
        await t.tap(find.text('AI 功能'));
        await t.pumpAndSettle();
        final field = find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is EntryField && w.label == '模型名称',
          ),
          matching: find.byType(TextField),
        );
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
        final anchor = t.getCenter(find.text('课程表').last);
        await t.drag(weekPages, Offset(-size.width * .64, 0));
        await t.pumpAndSettle();
        expect(t.getCenter(find.text('课程表').last), anchor);
        expect(t.getCenter(find.byTooltip('回到今天')).dx, lessThan(80));
        await t.tap(find.byTooltip('回到今天'));
        await t.pumpAndSettle();
        expect(find.text('第1周'), findsOneWidget);
        await close(t);
        model.dispose();
      },
    );
  }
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
        final viewport = t.getRect(find.byKey(const ValueKey('day-timeline')));
        // At midnight no empty hours are inserted. A scrolled timeline
        // keeps its initial offset while the assistant tip expands above it.
        final tip = t.getSize(find.byKey(const ValueKey('assistant-tip')));
        final target = minute == 5
            ? viewport.top + 8
            : viewport.center.dy + tip.height / 2;
        expect(t.getCenter(marker).dy, closeTo(target, .1));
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
