import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/tablet_navigation.dart';
import 'support.dart';
import 'support_ai.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final button = find.byWidgetPredicate(
    (w) => w is NexioPress && w.label == '设置',
  );
  final transition = find.byKey(const ValueKey('settings-morph'));
  final page = find.byType(SettingsPage);

  testWidgets('tablet settings stays attached to its tab when rotated', (
    t,
  ) async {
    setup(t, const Size(1220, 840));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const Home());
    final rail = find.byType(TabletNavigation);
    final marker = find.byKey(const ValueKey('nav-selection'));
    final start = t.getCenter(marker);
    final end = t.getCenter(button);
    await t.tap(button);
    await t.pump();
    await t.pump(const Duration(milliseconds: 48));
    expect(transition, findsNothing);
    expect(t.getCenter(marker).dy, inExclusiveRange(start.dy, end.dy));
    await t.pumpAndSettle();
    final state = t.state(page);
    t.view.physicalSize = const Size(780, 360);
    await t.pumpAndSettle();
    expect(t.state(page), same(state));
    expect(
      t.getTopLeft(page).dx,
      greaterThanOrEqualTo(t.getTopRight(rail).dx - .01),
    );
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 72));
    expect(page, findsOneWidget);
    await t.pumpAndSettle();
    expect(page, findsNothing);
    expect(rail, findsOneWidget);
    await close(t);
  });

  for (final size in const [Size(360, 780), Size(390, 844)]) {
    testWidgets(
      'settings opens from its visible button and returns after rotation $size',
      (t) async {
        setup(t, size);
        final m = fixture();
        addTearDown(m.dispose);
        await show(t, m, const Home());
        final source = t.getRect(button);
        await t.tap(button);
        await t.pump();
        await t.pump(const Duration(milliseconds: 48));
        final morph = t.widget<NexioMorphTransition>(transition);
        expect((morph.anchor!.center - source.center).distance, lessThan(2));
        expect(morph.sourceRadius, closeTo(source.height / 2, 1));
        expect(morph.sourceImage, isNotNull);
        final backdrop = find.byType(SnapshotWidget, skipOffstage: false).first;
        bool mirrored() =>
            t.widget<SnapshotWidget>(backdrop).controller.allowSnapshotting;
        expect(mirrored(), isTrue);
        expect(morph.animation.value, inExclusiveRange(0.0, 1.0));
        final early = t.getRect(page);
        expect(early.width, lessThan(size.width));
        expect(early.height, lessThan(size.height));
        await t.pumpAndSettle();
        expect(t.getSize(page), size);
        expect(mirrored(), isFalse);
        t.view.physicalSize = const Size(780, 360);
        await t.pumpAndSettle();
        expect(page, findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pump();
        await t.pump(const Duration(milliseconds: 72));
        expect(
          t.widget<NexioMorphTransition>(transition).animation.status,
          AnimationStatus.reverse,
        );
        await t.pumpAndSettle();
        expect(page, findsNothing);
        expect(mirrored(), isFalse);
        expect(button, findsOneWidget);
        expect(t.takeException(), isNull);
        await close(t);
      },
    );
  }

  testWidgets(
    'back from a nested page keeps settings and an interrupted open can reverse',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const Home());
      await t.tap(button);
      await t.pumpAndSettle();
      await t.tap(find.text('课表管理'));
      await t.pumpAndSettle();
      expect(find.byType(ScheduleSettings), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(page, findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(page, findsNothing);
      expect(button, findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets('reduce motion skips settings expansion', (t) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await show(t, m, const Home());
    await t.tap(button);
    await t.pump();
    await t.pump();
    expect(t.widget<NexioMorphTransition>(transition).animation.value, 1);
    expect(t.widget<NexioMorphTransition>(transition).sourceImage, isNull);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(button, findsOneWidget);
    await close(t);
  });
  for (final detail in [false, true]) {
    testWidgets(
      'iOS edge swipe cancels and commits on ${detail ? "a subpage" : "settings"}',
      (t) async {
        setup(t, const Size(390, 780));
        final m = fixture();
        addTearDown(m.dispose);
        await show(t, m, const Home());
        await t.tap(button);
        await t.pumpAndSettle();
        final list = find.byType(NexioSearch);
        final target = detail ? find.byType(ScheduleSettings) : page;
        if (detail) {
          await t.tap(find.text('课表管理'));
          await t.pumpAndSettle();
        }
        Future<void> swipe(double amount) async {
          final gesture = await t.startGesture(const Offset(2, 340));
          await gesture.moveBy(const Offset(25, 0));
          await t.pump(const Duration(milliseconds: 16));
          await gesture.moveBy(Offset(amount, 0));
          await t.pump(const Duration(milliseconds: 140));
          final moved = t.getRect(target);
          expect(moved.left, greaterThan(25));
          expect(moved.width, closeTo(390, 1));
          await gesture.up();
          await t.pumpAndSettle();
        }

        await swipe(64);
        expect(target, findsOneWidget);
        expect(t.getRect(target).left, 0);
        await swipe(284);
        expect(target, findsNothing);
        expect(detail ? list : button, findsOneWidget);
        expect(t.takeException(), isNull);
        await close(t);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'PR 136 restores the scrolled settings list after opening a result',
    (t) async {
      setup(t, const Size(360, 510));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const SettingsPage());
      final view = find.byType(CustomScrollView).first;
      await t.drag(view, const Offset(0, -380));
      await t.pumpAndSettle();
      final backup = find.text('备份与同步');
      final y = t.getTopLeft(backup).dy;
      expect(y, inExclusiveRange(60, 490));
      await t.tap(backup);
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.getTopLeft(backup).dy, closeTo(y, .5));
      await close(t);
    },
  );

  for (final index in [0, 1, 2, 3, 4]) {
    testWidgets(
      'PR 136 search matches translated terms and survives resize $index',
      (t) async {
        setup(t, const Size(390, 700));
        final m = fixture(language: index);
        addTearDown(m.dispose);
        await show(t, m, const SettingsPage());
        final field = find.descendant(
          of: find.byType(NexioSearch),
          matching: find.byType(TextField),
        );
        String tr(String s) => Strings.translate(index, s);
        final query = '  ${tr('桌面小部件').toUpperCase()} ';
        await t.enterText(field, query);
        await t.pumpAndSettle();
        expect(find.text(tr('课表管理')), findsNothing);
        await t.tap(find.text(tr('桌面小部件')));
        await t.pumpAndSettle();
        expect(field, findsNothing);
        t.view.physicalSize = const Size(914, 700);
        await t.pumpAndSettle();
        expect(t.widget<TextField>(field).controller!.text, query);
        t.view.physicalSize = const Size(390, 700);
        await t.pumpAndSettle();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(t.widget<TextField>(field).controller!.text, query);
        await t.tap(find.byTooltip(tr('取消')));
        await t.pumpAndSettle();
        expect(find.text(tr('课程提醒')), findsOneWidget);
        await close(t);
      },
    );
  }
  testWidgets(
    'turning a phone mid-swipe preserves the editor and cancels the drag',
    (t) async {
      setup(t, const Size(390, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const SettingsPage());
      final field = await openCustomModel(t);
      await t.enterText(field, 'local-draft');
      await t.pumpAndSettle();
      final controller = t.widget<TextField>(field).controller!;
      final before = t.getTopLeft(field).dx;
      final gesture = await t.startGesture(const Offset(1, 365));
      await gesture.moveBy(const Offset(26, 0));
      await t.pump(const Duration(milliseconds: 32));
      await gesture.moveBy(const Offset(230, 0));
      await t.pump();
      expect(t.getTopLeft(field).dx, greaterThan(before + 190));
      t.view.physicalSize = const Size(980, 610);
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      expect(find.byType(NexioSearch), findsOneWidget);
      expect(t.widget<TextField>(field).controller, same(controller));
      t.view.physicalSize = const Size(390, 780);
      await t.pumpAndSettle();
      expect(find.byType(NexioSearch), findsNothing);
      expect(controller.text, 'local-draft');
      expect(t.getTopLeft(field).dx, closeTo(before, .5));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(NexioSearch), findsOneWidget);
      expect(field, findsNothing);
      await close(t);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
