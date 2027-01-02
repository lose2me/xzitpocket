import 'dart:ui'
    show
        DisplayFeature,
        DisplayFeatureState,
        DisplayFeatureType,
        SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/day_pager.dart';
import 'package:xzitpocket/ui/week_pager.dart';
import 'package:xzitpocket/ui/tablet_layout.dart';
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

  Future<void> checkLabels(WidgetTester t) async {
    await t.pump();
    final context = t.element(rail);
    final labels = [
      for (final title in ['今日', '课程表', '设置'])
        find.descendant(of: rail, matching: find.text(context.tr(title))),
    ];
    for (int tick = 0; tick < 40; tick++) {
      await t.pump(const Duration(milliseconds: 8));
      final boxes = labels.map(t.getRect).toList();
      for (int i = 1; i < boxes.length; i++) {
        expect(
          boxes[i - 1].overlaps(boxes[i]),
          isFalse,
          reason: 'frame $tick, $boxes',
        );
      }
    }
    await t.pumpAndSettle();
  }

  testWidgets(
    'system back dismisses the portrait rail before leaving the current tab',
    (t) async {
      setup(t, const Size(800, 1280));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.tap(find.bySemanticsLabel('今日'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('展开侧栏'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(model.prefs['tabletNav'], 0);
      expect(today, findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(week, findsOneWidget);
      await close(t);
    },
  );
  Finder destination(String label) =>
      find.descendant(of: rail, matching: find.bySemanticsLabel(label));

  testWidgets(
    'the Settings tab keeps the rail beside the list and the right stack',
    (t) async {
      setup(t, const Size(1280, 800));
      final model = fixture()..put('tabletNav', 1);
      addTearDown(model.dispose);
      await show(t, model, const Home());
      final selected = find.byKey(const ValueKey('nav-selection'));
      final start = t.getCenter(selected);
      final gear = destination('设置');
      final finish = t.getCenter(gear);
      await t.tap(gear);
      await t.pump();
      await t.pump(const Duration(milliseconds: 75));
      expect(t.getCenter(selected).dy, inExclusiveRange(start.dy, finish.dy));
      await t.pumpAndSettle();
      expect((t.getCenter(selected) - finish).distance, lessThan(.5));
      expect(week, findsNothing);
      expect(today, findsNothing);
      final settings = find.byType(SettingsPage);
      final field = find.byKey(const ValueKey('settings-search'));
      final divider = find.descendant(
        of: settings,
        matching: find.byType(VerticalDivider),
      );
      expect(t.getTopLeft(settings).dx, closeTo(1280 * .22, .1));
      expect(t.getTopRight(rail).dx, lessThanOrEqualTo(t.getTopLeft(field).dx));
      expect(t.getTopLeft(divider).dx, closeTo(1280 * .61, .5));
      expect(find.byTooltip('返回'), findsNothing);
      await t.tap(find.text('上课时间'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('作息方案')).dx,
        greaterThan(t.getTopRight(divider).dx),
      );
      expect(destination('课程表'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('作息方案'), findsNothing);
      expect(find.text('上课时间'), findsOneWidget);

      double firstCard(String title) => t
          .getTopLeft(
            find.ancestor(
              of: find.text(title),
              matching: find.byType(NexioCard),
            ),
          )
          .dy;
      final panelTop = firstCard('开始上课日期');
      await t.tap(find.text('AI 功能'));
      await t.pumpAndSettle();
      expect(firstCard('MCP 服务'), panelTop);

      await t.tap(find.byTooltip('收起侧栏'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(settings).dx, closeTo(96, .01));
      await t.tap(find.byTooltip('展开侧栏'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('切换到顶部导航'));
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(rail).dy,
        lessThanOrEqualTo(t.getTopLeft(settings).dy),
      );
      expect(t.getTopLeft(settings).dx, 0);
      await t.tap(destination('今日'));
      await t.pumpAndSettle();
      expect(settings, findsNothing);
      expect(today, findsOneWidget);
      expect(rail, findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'narrowing the Settings tab keeps the search and a nested editor',
    (t) async {
      setup(t, const Size(1194, 834));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.tap(destination('设置'));
      await t.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-search'));
      await t.enterText(
        find.descendant(of: field, matching: find.byType(TextField)),
        '课程时间',
      );
      await t.pumpAndSettle();
      await t.tap(find.text('上课时间').first);
      await t.pumpAndSettle();
      expect(find.text('作息方案'), findsOneWidget);
      t.view.physicalSize = const Size(390, 820);
      await t.pumpAndSettle();
      expect(rail, findsNothing);
      expect(find.text('作息方案'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('作息方案'), findsNothing);
      expect(find.text('课程时间').hitTestable(), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('课程时间'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(SettingsPage), findsNothing);
      expect(week, findsOneWidget);
      await close(t);
    },
  );

  testWidgets('reversing a tablet Settings switch preserves the source week', (
    t,
  ) async {
    setup(t, const Size(950, 735));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const Home());
    final state = t.state(find.byType(WeekPager));
    await t.tap(destination('设置'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await t.tap(destination('课程表'));
    await t.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    expect(t.state(find.byType(WeekPager)), same(state));
    await close(t);
  });

  testWidgets(
    'settings keeps the physical divider after the rail takes space',
    (t) async {
      setup(t, const Size(780, 730));
      final model = fixture();
      addTearDown(model.dispose);
      await show(
        t,
        model,
        const Home(),
        features: const [
          DisplayFeature(
            bounds: Rect.fromLTWH(345, 0, 30, 730),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureFlat,
          ),
        ],
      );
      await t.tap(destination('设置'));
      await t.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-search'));
      expect(t.getTopRight(field).dx, lessThanOrEqualTo(345));
      expect(
        t.getTopLeft(field).dx,
        greaterThanOrEqualTo(t.getTopRight(rail).dx),
      );
      expect(t.getTopLeft(find.text('上课时间')).dx, greaterThanOrEqualTo(375));
      await t.tap(find.text('上课时间'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('作息方案')).dx, greaterThanOrEqualTo(375));
      expect(t.getTopRight(field).dx, lessThanOrEqualTo(345));
      await close(t);
    },
  );

  testWidgets(
    'the keyboard resizes the settings editor without moving the navigation or hiding the list',
    (t) async {
      setup(t, const Size(1280, 800));
      final model = fixture()
        ..put('tabletNav', 1)
        ..put('tabletSplit', false);
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.tap(destination('设置'));
      await t.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-search'));
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      final originalRail = t.getRect(rail);
      await t.tap(input);
      await t.pumpAndSettle();
      final original = t.getRect(field);
      for (final ime in [160.0, 444.0, 560.0, 0.0]) {
        await show(t, model, const Home(), keyboard: ime);
        await t.pumpAndSettle();
        expect(t.getRect(rail), originalRail, reason: 'height $ime');
        expect(t.getRect(field), original);
        expect(input.hitTestable(), findsOneWidget);
        final cell = find.text('开始上课日期');
        expect(cell, findsOneWidget, reason: 'height $ime');
        expect(cell.hitTestable(), findsOneWidget, reason: 'height $ime');
      }
      await t.enterText(input, '课程时间');
      await t.pumpAndSettle();
      expect(find.text('上课时间').hitTestable(), findsNWidgets(2));
      final results = find.ancestor(
        of: find.text('课表管理/上课时间'),
        matching: find.byType(NexioCard),
      );
      expect(
        t.getTopLeft(results).dy - t.getBottomLeft(field).dy,
        closeTo(34, .1),
      );
      await close(t);
    },
  );

  testWidgets(
    'accessibility can reach the list and keyboard while a detail route is active',
    (t) async {
      setup(t, const Size(1280, 800));
      final model = fixture()..put('tabletNav', 1);
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.tap(destination('设置'));
      await t.pumpAndSettle();
      for (final label in ['上课时间', '作息方案']) {
        expect(find.semantics.byLabel(RegExp(label)), findsOne);
        expect(find.semantics.byLabel(RegExp('课程提醒')), findsOne);
        expect(
          find.semantics.byPredicate((n) => n.flagsCollection.isTextField),
          findsOne,
        );
        if (label == '上课时间') {
          await t.tap(find.text(label));
          await t.pumpAndSettle();
        }
      }
      await t.tap(find.byKey(const ValueKey('settings-search')));
      await t.pumpAndSettle();
      await show(t, model, const Home(), keyboard: 444);
      await t.pumpAndSettle();
      expect(find.semantics.byAction(SemanticsAction.setText), findsOne);
      await close(t);
    },
  );
  for (final docked in [false, true]) {
    testWidgets(
      'sliding to Settings honours cancel and keeps the previous page, docked $docked',
      (t) async {
        setup(t, const Size(900, 1100));
        final model = fixture()..put('tabletNav', docked ? 2 : 0);
        addTearDown(model.dispose);
        await show(t, model, const Home());
        final gear = find.descendant(
          of: rail,
          matching: find.bySemanticsLabel('设置'),
        );
        final label = find.descendant(
          of: rail,
          matching: find.bySemanticsLabel('课程表'),
        );
        final marker = find.byKey(const ValueKey('nav-selection'));
        for (final cancelled in [true, false]) {
          final start = t.getCenter(label);
          final delta = t.getCenter(gear) - start;
          final gesture = await t.startGesture(start);
          await gesture.moveBy(delta * .5);
          await t.pump(const Duration(milliseconds: 32));
          await gesture.moveBy(delta * .5);
          await t.pump(const Duration(milliseconds: 32));
          expect(find.byType(SettingsPage), findsNothing);
          if (cancelled) {
            await gesture.cancel();
            await t.pumpAndSettle();
            expect(find.byType(SettingsPage), findsNothing);
            expect((t.getCenter(marker) - start).distance, lessThan(.1));
          } else {
            await gesture.up();
            await t.pumpAndSettle();
            expect(find.byType(SettingsPage), findsOneWidget);
            await t.binding.handlePopRoute();
            await t.pumpAndSettle();
            expect(find.byType(SettingsPage), findsNothing);
            expect((t.getCenter(marker) - start).distance, lessThan(.1));
            expect(week, findsOneWidget);
          }
        }
        await close(t);
      },
    );
  }
  testWidgets(
    'folding mid expansion docks above the narrow leaf without crossing the hinge',
    (t) async {
      setup(t, const Size(850, 740));
      final model = fixture();
      addTearDown(model.dispose);
      final folded = ValueNotifier(false);
      addTearDown(folded.dispose);
      await show(
        t,
        model,
        ValueListenableBuilder(
          valueListenable: folded,
          child: const Home(),
          builder: (context, narrow, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              displayFeatures: narrow
                  ? const [
                      DisplayFeature(
                        bounds: Rect.fromLTWH(280, 0, 22, 740),
                        type: DisplayFeatureType.hinge,
                        state: DisplayFeatureState.postureFlat,
                      ),
                    ]
                  : const [],
            ),
            child: child!,
          ),
        ),
      );
      await t.tap(find.byTooltip('展开侧栏'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 120));
      expect(t.getSize(rail).width, inExclusiveRange(96, 212));
      folded.value = true;
      await t.pump();
      expect(t.takeException(), isNull);
      expect(t.getTopRight(rail).dx, lessThanOrEqualTo(280));
      expect(t.getTopRight(today).dx, lessThanOrEqualTo(280));
      expect(t.getTopLeft(week).dx, greaterThanOrEqualTo(302));
      expect(model.prefs['tabletNav'], 1);
      folded.value = false;
      await t.pumpAndSettle();
      expect(t.getSize(rail).width, 212);
      expect(model.prefs['tabletNav'], 1);
      await close(t);
    },
  );
  testWidgets(
    'large type stays separated in both directions above a short table',
    (t) async {
      setup(t, const Size(920, 460));
      final model = fixture(language: 4)..put('tabletNav', 1);
      addTearDown(model.dispose);
      await show(t, model, const Home(), scale: 1.55);
      for (final action in ['切换到顶部导航', '切换到侧栏']) {
        await t.tap(find.byTooltip(t.element(rail).tr(action)));
        await checkLabels(t);
      }
      await close(t);
    },
  );
  testWidgets('tablet title and direct tools share the top row at 800 dp', (
    t,
  ) async {
    setup(t, const Size(800, 1280));
    final model = fixture()..put('tabletNav', 2);
    addTearDown(model.dispose);
    await show(t, model, const Home());
    Finder tool(String title) =>
        find.byWidgetPredicate((w) => w is NexioPress && w.label == title);
    expect(t.getTopLeft(week).dy, 0);
    expect(t.getTopLeft(find.text('第1周')).dx, 46);
    expect(find.byType(NexioMorphMenu), findsNothing);
    expect(tool('切换课表'), findsNothing);
    expect(t.getTopRight(find.text('第1周')).dx, lessThan(t.getTopLeft(rail).dx));
    expect(t.getTopRight(rail).dx, lessThan(t.getTopLeft(tool('课表外观')).dx));
    await t.tap(tool('时间轴视图'));
    await t.pumpAndSettle();
    expect(model.style.flag('timeline'), isTrue);
    expect(model.style.flag('dayTimeline'), isFalse);
    await t.tap(tool('周视图'));
    await t.pumpAndSettle();
    expect(model.style.flag('timeline'), isFalse);
    await t.tap(find.byTooltip('切换到侧栏'));
    await t.pumpAndSettle();
    expect(find.text('切换课表'), findsOneWidget);
    await t.tap(find.byTooltip('切换到顶部导航'));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(680, 960);
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(week).dy,
      greaterThanOrEqualTo(t.getBottomLeft(rail).dy),
    );
    await close(t);
  });
  testWidgets(
    'portrait sidebar overlays Today without reflow and dismisses outside',
    (t) async {
      setup(t, const Size(800, 1280));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.tap(find.bySemanticsLabel('今日'));
      await t.pumpAndSettle();
      final area = t.getRect(today);
      final pager = t.state(find.byType(DayPager));
      expect(area.left, 96);
      await t.tap(find.byTooltip('展开侧栏'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      expect(t.getSize(rail).width, inExclusiveRange(96, 212));
      expect(t.getRect(today), area);
      await t.pumpAndSettle();
      expect(t.getSize(rail).width, 212);
      for (final title in ['今日', '课程表', '设置', '课程管理', '切换课表']) {
        final label = find.descendant(of: rail, matching: find.text(title));
        expect(t.getTopLeft(label).dx, 79, reason: title);
        expect(
          find.descendant(of: rail, matching: find.bySemanticsLabel(title)),
          findsOneWidget,
          reason: title,
        );
      }
      expect(t.getRect(today), area);
      await t.tapAt(const Offset(700, 480));
      await t.pumpAndSettle();
      expect(t.getSize(rail).width, 96);
      expect(t.getRect(today), area);
      expect(t.state(find.byType(DayPager)), same(pager));
      expect(model.prefs['tabletNav'], 0);
      await close(t);
    },
  );

  testWidgets(
    'landscape sizes the page once and follows the panel during a dock reversal',
    (t) async {
      setup(t, const Size(1280, 800));
      final model = fixture()..put('tabletSplit', false);
      addTearDown(model.dispose);
      await show(t, model, const Home());
      final state = t.state(find.byType(WeekPager));
      await t.tap(find.byTooltip('展开侧栏'));
      await t.pump();
      final width = t.getSize(week).width;
      expect(width, closeTo(1280 * .78, .01));
      for (final ms in [32, 40, 90, 150]) {
        await t.pump(Duration(milliseconds: ms));
        expect(t.getSize(week).width, width);
        expect(t.getTopLeft(week).dx, closeTo(t.getTopRight(rail).dx, .01));
      }
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('切换到顶部导航'));
      await t.pump();
      expect(t.getTopLeft(week).dx, closeTo(1280 * .22, .01));
      await t.pump(const Duration(milliseconds: 85));
      final mid = t.getRect(rail);
      expect(mid.left, inExclusiveRange(0, 450));
      expect(mid.height, inExclusiveRange(48, 800));
      expect(t.getTopLeft(week).dx, inExclusiveRange(0, 1280 * .22));
      await t.tap(find.byTooltip('切换到侧栏'));
      await t.pump();
      expect(t.getRect(rail).left, closeTo(mid.left, .01));
      expect(t.getRect(rail).height, closeTo(mid.height, .01));
      await t.pumpAndSettle();
      expect(t.getSize(rail).width, 1280 * .22);
      expect(t.state(find.byType(WeekPager)), same(state));
      await t.tap(find.byTooltip('切换到顶部导航'));
      await checkLabels(t);
      expect(t.getSize(rail).height, 48);
      expect(t.getCenter(rail).dx, 640);
      expect(
        find.descendant(of: rail, matching: find.text('设置')),
        findsOneWidget,
      );
      await close(t);
    },
  );

  testWidgets(
    'the rail backdrop continues under the taskbar but its back action stays above it',
    (t) async {
      setup(t, const Size(1280, 800));
      const system = FakeViewPadding(top: 24, bottom: 56);
      t.view.padding = system;
      t.view.viewPadding = system;
      final model = fixture()..put('tabletSplit', false);
      addTearDown(model.dispose);
      await show(t, model, const Home());
      expect(t.getBottomLeft(rail).dy, 800);
      await t.drag(weekPages, const Offset(-810, 0));
      await t.pumpAndSettle();
      final back = find.descendant(of: rail, matching: find.byTooltip('回到本周'));
      expect(t.getBottomLeft(back).dy, lessThanOrEqualTo(744));
      await t.tap(back);
      await t.pumpAndSettle();
      expect(find.text('第1周'), findsOneWidget);
      await close(t);
    },
  );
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

      expect(t.getSize(rail).width, 96);
      final compactToday = find.byTooltip('今日');
      final compactWeek = find.byTooltip('课程表');
      expect(t.getCenter(compactToday), const Offset(54, 88));
      expect(t.getCenter(compactWeek), const Offset(54, 140));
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
      expect(t.getSize(rail).width, inExclusiveRange(96, 1280 * .22));
      await t.pumpAndSettle();
      expect(t.getSize(rail).width, 1280 * .22);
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
      await t.tap(find.bySemanticsLabel('今日'));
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
      await finishDaySwipe(t);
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
