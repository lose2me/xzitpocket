import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/holidays.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/transfer.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  double glass(WidgetTester t) => NexioTopBarMaterial.progressOf(
    t.element(find.byType(PageAction).first),
  ).value;

  for (final tabbed in [false, true]) {
    testWidgets('live text scaling updates title travel with tabs=$tabbed', (
      t,
    ) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final scale = ValueNotifier(1.0);
      addTearDown(scale.dispose);
      await show(
        t,
        m,
        ValueListenableBuilder(
          valueListenable: scale,
          builder: (context, factor, page) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(factor)),
            child: page!,
          ),
          child: PageShell(
            '设置',
            scrollController: tabbed ? null : scroll,
            tabs: tabbed
                ? PageTabs(
                    ['甲', '乙'],
                    0,
                    (_) {},
                    (_) => const [SizedBox(height: 120)],
                  )
                : null,
            children: const [SizedBox(height: 120)],
          ),
        ),
      );
      await t.pumpAndSettle();
      final controller = tabbed
          ? t
                .state<NestedScrollViewState>(find.byType(NestedScrollView))
                .outerController
          : scroll;
      for (final factor in [1.0, 1.6, 1.0]) {
        scale.value = factor;
        await t.pumpAndSettle();
        controller.jumpTo(40);
        await t.pumpAndSettle();
        expect(controller.offset, closeTo(43.5 * factor, .01));
      }
      await close(t);
    });
  }

  for (final scale in [1.0, 1.6]) {
    testWidgets('short pages settle on a complete title at $scale', (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await show(
        t,
        m,
        PageShell(
          '问题反馈',
          scrollController: controller,
          children: const [SizedBox(height: 180)],
        ),
        scale: scale,
      );
      await t.pumpAndSettle();
      final travel = 43.5 * scale;
      expect(controller.position.maxScrollExtent, closeTo(travel, .01));
      controller.jumpTo(.38 * travel);
      await t.pumpAndSettle();
      expect(controller.offset, closeTo(0, .01));
      controller.jumpTo(.72 * travel);
      await t.pump();
      await t.pump(const Duration(milliseconds: 65));
      expect(controller.offset, inExclusiveRange(.72 * travel, travel));
      await t.pumpAndSettle();
      expect(controller.offset, closeTo(travel, .01));
      expect(glass(t), 0);
      await close(t);
    });
  }

  testWidgets(
    'glass follows content after the title folds and leaves flings free',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await show(
        t,
        m,
        PageShell(
          '更新日志',
          scrollController: controller,
          children: const [SizedBox(height: 2600)],
        ),
      );
      await t.pumpAndSettle();
      for (final distance in [43.5, 53.5, 55.5, 0.0]) {
        controller.jumpTo(distance);
        await t.pumpAndSettle();
        expect(glass(t), distance > 53.5 ? 1 : 0, reason: 'at $distance');
      }
      await t.flingFrom(const Offset(160, 635), const Offset(0, -140), 1000);
      await t.pumpAndSettle();
      expect(controller.offset, greaterThan(160));
      expect(glass(t), 1);
      await close(t);
    },
  );

  testWidgets(
    'a tab earns its own button background after passing the pinned strip',
    (t) async {
      setup(t, const Size(360, 600));
      final m = fixture();
      addTearDown(m.dispose);
      var tab = 0;
      await show(
        t,
        m,
        StatefulBuilder(
          builder: (context, refresh) => PageShell(
            '导入导出',
            tabs: PageTabs(
              ['导入', '导出'],
              tab,
              (next) => refresh(() => tab = next),
              (n) => [SizedBox(height: n == 0 ? 2200 : 180)],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final scroll = t.state<NestedScrollViewState>(
        find.byType(NestedScrollView),
      );
      scroll.outerController.jumpTo(34);
      await t.pumpAndSettle();
      expect(scroll.outerController.offset, closeTo(43.5, .01));
      expect(glass(t), 0);
      await t.dragFrom(const Offset(145, 447), const Offset(0, -150));
      await t.pumpAndSettle();
      expect(glass(t), 1);
      await t.tap(find.text('导出'));
      await t.pumpAndSettle();
      expect(glass(t), 0);
      await t.tap(find.text('导入'));
      await t.pumpAndSettle();
      expect(glass(t), 1);
      await close(t);
    },
  );

  testWidgets('the back icon shifts 2 dp inside a full page action', (t) async {
    setup(t, const Size(360, 780));
    for (final dark in [false, true]) {
      final model = fixture(dark: dark);
      addTearDown(model.dispose);
      await show(t, model, const PageShell('课表管理'));
      final back = find.byTooltip('返回');
      final icon = find.descendant(of: back, matching: find.byType(NexioIcon));
      expect(t.getSize(icon), const Size.square(25));
      expect(t.getCenter(icon).dx, 35);
      expect(t.getCenter(back).dx, 37);
      expect(t.getSize(back).height, greaterThanOrEqualTo(48));
      expect(
        t.widget<NexioIcon>(icon).color,
        (dark ? Colors.white : Colors.black).withValues(alpha: .85),
      );
      await close(t);
    }
  });

  testWidgets('an expanded title stays below the toolbar as text grows', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final model = fixture();
    addTearDown(model.dispose);
    for (final scale in [1.0, 1.35, 2.0]) {
      await show(t, model, const TransferPage(), scale: scale);
      await t.pumpAndSettle();
      final title = t.getRect(find.text('导入导出'));
      final back = t.getRect(find.byTooltip('返回'));
      expect(
        title.top,
        greaterThanOrEqualTo(back.bottom),
        reason: 'scale $scale',
      );
      expect(title.bottom, lessThan(t.getTopLeft(find.text('导入')).dy));
      await close(t);
    }
  });

  testWidgets('a large title in an embedded tab stays inside its pane', (
    t,
  ) async {
    setup(t, const Size(410, 600));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const TransferPage(embedded: true), scale: 2);
    await t.pumpAndSettle();
    final title = t.getRect(find.text('导入导出'));
    expect(title.top, greaterThanOrEqualTo(0));
    expect(title.bottom, lessThan(t.getTopLeft(find.text('导入')).dy));
    await close(t);
  });

  testWidgets(
    'pinned selector, partial page drag, tap reversal and independent list offsets',
    (t) async {
      setup(t, const Size(390, 614));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const TransferPage());
      await t.pumpAndSettle();
      final title = find.text('AI 文本导入');
      final x = t.getCenter(title).dx;
      final gesture = await t.startGesture(const Offset(315, 294));
      await gesture.moveBy(const Offset(-50, 0));
      await t.pump();
      await gesture.moveBy(const Offset(-120, 0));
      await t.pump(const Duration(milliseconds: 16));
      expect(t.getCenter(title).dx, lessThan(x - 100));
      expect(t.getCenter(find.text('选择课表')).dx, greaterThan(200));
      expect(find.text('导出').hitTestable(), findsOneWidget);
      await gesture.moveBy(const Offset(-125, 0));
      await gesture.up();
      await t.pumpAndSettle();
      expect(find.text('选择课表').hitTestable(), findsOneWidget);
      await t.dragFrom(const Offset(150, 512), const Offset(0, -410));
      await t.pumpAndSettle();
      final action = find.text('同步到日历');
      expect(action.hitTestable(), findsOneWidget);
      final before = t.getCenter(action).dy;
      expect(find.text('导入').hitTestable(), findsOneWidget);
      expect(t.getCenter(find.text('导入')).dy, lessThan(115));
      await t.tap(find.text('导入'));
      await t.pump();
      await t.pump(); // start the page controller after layout
      await t.pump(const Duration(milliseconds: 100));
      expect(t.getCenter(action).dx, greaterThan(x + 10));
      await t.pumpAndSettle();
      expect(title.hitTestable(), findsOneWidget);
      await t.tap(find.text('导出'));
      await t.pumpAndSettle();
      expect(t.getCenter(action).dy, closeTo(before, 1));
      await close(t);
    },
  );

  testWidgets(
    'supplementary transfer tools expand only on the selected tab and follow search results',
    (t) async {
      setup(t, const Size(360, 780));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const TransferPage());
      await t.pumpAndSettle();
      final tools = find.byTooltip('其他操作').hitTestable();
      expect(find.text('粘贴课表数据'), findsNothing);
      await t.tap(tools);
      await t.pumpAndSettle();
      expect(find.text('粘贴课表数据').hitTestable(), findsOneWidget);
      await t.tap(find.text('导出').hitTestable());
      await t.pumpAndSettle();
      expect(find.text('导出文本'), findsNothing);
      await t.tap(tools);
      await t.pumpAndSettle();
      for (final label in ['复制课表数据', '日历提醒', '同步日程与考试', '导出文本']) {
        expect(find.text(label), findsOneWidget);
      }
      await t.tap(tools);
      await t.pumpAndSettle();
      expect(find.text('同步日程与考试'), findsNothing);
      await show(t, model, const TransferPage(exportFirst: true, tools: true));
      await t.pumpAndSettle();
      expect(find.text('同步日程与考试'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'holiday actions track a swipe, and the pinned strip respects text scaling',
    (t) async {
      setup(t, const Size(320, 560));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const HolidaysPage(), scale: 1.45);
      expect(find.byTooltip('导入法定节假日'), findsOneWidget);
      await t.dragFrom(const Offset(280, 283), const Offset(-244, 0));
      await t.pumpAndSettle();
      expect(find.text('添加教学周重组规则').hitTestable(), findsOneWidget);
      expect(find.byTooltip('导入法定节假日'), findsOneWidget);
      expect(
        t.getBottomLeft(find.text('年度安排')).dy,
        lessThan(t.getTopLeft(find.text('教学周重组')).dy),
      );
      await t.tap(find.text('年度安排'));
      await t.pumpAndSettle();
      expect(find.text('年份').hitTestable(), findsOneWidget);
      expect(find.byTooltip('导入法定节假日'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'a small split export pane can open and cancel sharing without touching the network',
    (t) async {
      setup(t, const Size(374, 630));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const TransferPage(embedded: true, exportFirst: true));
      await t.pumpAndSettle();
      await t.tap(find.text('口令分享导出'));
      await t.pumpAndSettle();
      expect(find.textContaining('nexioschedule.icu'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(find.textContaining('nexioschedule.icu'), findsNothing);
      expect(find.text('口令分享导出').hitTestable(), findsOneWidget);
      await close(t);
    },
  );
}
