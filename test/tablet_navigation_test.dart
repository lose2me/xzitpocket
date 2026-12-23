import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/day_pager.dart';
import 'package:xzitpocket/ui/week_pager.dart';
import 'package:xzitpocket/ui/tablet_navigation.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final rail = find.byType(TabletNavigation);
  final today = find.byKey(const ValueKey('home-page-0'));
  final week = find.byKey(const ValueKey('home-page-1'));

  testWidgets(
    'rail, top and side by side retain the visible week across resize',
    (t) async {
      setup(t, const Size(1280, 800));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const Home());
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      expect(t.getSize(rail).width, 88);
      expect(t.getTopRight(today).dx, lessThanOrEqualTo(t.getTopLeft(week).dx));
      final pager = t.widget<PageView>(weekPages).controller;
      await t.drag(weekPages, const Offset(-500, 0));
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);

      await t.tap(find.byTooltip('展开侧栏'));
      await t.pump();
      final dayWidget = t.widget(find.byType(DayPager));
      final weekWidget = t.widget(find.byType(WeekPager));
      await t.pump(const Duration(milliseconds: 70));
      expect(t.widget(find.byType(DayPager)), same(dayWidget));
      expect(t.widget(find.byType(WeekPager)), same(weekWidget));
      expect(t.getSize(rail).width, inExclusiveRange(88, 292));
      await t.pumpAndSettle();
      expect(t.getSize(rail).width, 292);
      expect(m.prefs['tabletNav'], 1);
      await tap(find.text('切换到单页'));
      expect(m.prefs['tabletSplit'], isFalse);
      expect(today, findsNothing);
      await tap(find.byTooltip('切换到顶部导航'));
      expect(m.prefs['tabletNav'], 2);
      expect(t.getSize(rail).height, lessThan(60));
      expect(t.getTopLeft(week).dx, 0);
      await tap(find.text('今日'));
      expect(today, findsOneWidget);
      await tap(find.byTooltip('切换到双栏'));
      expect(m.prefs['tabletSplit'], isTrue);
      expect(
        t.getTopLeft(week).dy,
        greaterThanOrEqualTo(t.getBottomLeft(rail).dy - 1),
      );
      await tap(find.text('课程表'));
      expect(find.text('第2周'), findsOneWidget);
      for (final size in const [
        Size(820, 1180),
        Size(390, 750),
        Size(1060, 720),
        Size(1280, 800),
      ]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        expect(rail, size.width >= 600 ? findsOneWidget : findsNothing);
        expect(m.prefs['tabletNav'], 2);
        expect(find.text('第2周'), findsOneWidget);
        expect(t.widget<PageView>(weekPages).controller, same(pager));
      }
      await close(t);
      await show(t, m, const Home());
      expect(t.widget<TabletNavigation>(rail).layout.top, isTrue);
      expect(today, findsOneWidget);
      await tap(find.byTooltip('切换到侧栏'));
      await tap(find.byTooltip('收起侧栏'));
      expect(m.prefs['tabletNav'], 0);
      await close(t);
    },
  );

  testWidgets(
    'a book hinge takes priority without replacing the user’s saved layout',
    (t) async {
      setup(t, const Size(780, 730));
      final m = fixture()
        ..put('tabletSplit', false)
        ..put('tabletNav', 2);
      addTearDown(m.dispose);
      await show(
        t,
        m,
        const Home(),
        features: const [
          DisplayFeature(
            bounds: Rect.fromLTWH(345, 0, 30, 730),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureFlat,
          ),
        ],
      );
      expect(t.getTopRight(today).dx, lessThanOrEqualTo(345));
      expect(t.getTopLeft(week).dx, greaterThanOrEqualTo(375));
      expect(t.widget<TabletNavigation>(rail).layout.mode, TabletMode.rail);
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      expect(t.getTopRight(today).dx, lessThanOrEqualTo(345));
      expect(t.getTopLeft(week).dx, greaterThanOrEqualTo(375));
      await show(t, m, const Home());
      await t.pumpAndSettle();
      expect(t.widget<TabletNavigation>(rail).layout.mode, TabletMode.top);
      expect(week, findsNothing);
      expect(m.prefs['tabletSplit'], isFalse);
      await close(t);
    },
  );

  testWidgets(
    'narrow book panels keep every tab on the left side of the hinge',
    (t) async {
      setup(t, const Size(592, 730));
      final model = fixture()..put('tabletNav', 1);
      addTearDown(model.dispose);
      await show(
        t,
        model,
        const Home(),
        features: const [
          DisplayFeature(
            bounds: Rect.fromLTWH(280, 0, 22, 730),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureFlat,
          ),
        ],
      );
      await t.pumpAndSettle();
      expect(t.widget<TabletNavigation>(rail).layout.top, isTrue);
      expect(t.getTopRight(rail).dx, lessThanOrEqualTo(280));
      expect(t.getSize(today).width, greaterThan(260));
      expect(t.getTopLeft(week).dx, greaterThanOrEqualTo(302));
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      await t.dragFrom(const Offset(206, 504), const Offset(-194, 0));
      await t.pumpAndSettle();
      expect(find.byTooltip('回到今天'), findsOneWidget);
      expect(t.getTopRight(find.byTooltip('回到今天')).dx, lessThanOrEqualTo(280));
      expect(model.prefs['tabletNav'], 1);
      expect(t.takeException(), isNull);
      await close(t);
    },
  );
  for (final pref in [0, 1, 2]) {
    testWidgets(
      'large type at the navigation breakpoints, preferred mode $pref',
      (t) async {
        setup(t, const Size(1050, 720));
        final m = fixture(language: 4)..put('tabletNav', pref);
        addTearDown(m.dispose);
        for (final size in const [
          Size(1050, 720),
          Size(600, 360),
          Size(600, 208),
          Size(920, 420),
          Size(930, 740),
          Size(820, 1200),
          Size(1150, 620),
          Size(1400, 980),
        ]) {
          t.view.physicalSize = size;
          await show(t, m, const Home(), scale: 1.55);
          await t.pumpAndSettle();
          expect(rail, findsOneWidget);
          expect(t.takeException(), isNull, reason: size.toString());
          expect(m.prefs['tabletNav'], pref);
        }
        await close(t);
      },
    );
  }
}
