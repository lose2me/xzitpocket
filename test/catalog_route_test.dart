import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/catalog.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final button = find.byWidgetPredicate(
    (w) => w is NexioPress && w.label == '切换课表',
  );
  final clip = find.byKey(const ValueKey('catalog-scene'));
  final page = find.byType(CatalogPage);

  Future<AppModel> open(WidgetTester t, {bool reduce = false}) async {
    setup(t, const Size(360, 780));
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduce);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final m = fixture();
    addTearDown(m.dispose);
    m.library.schedules.add(Schedule(name: 'Other', folder: ''));
    await show(t, m, const Home());
    await t.tap(button);
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    return m;
  }

  double rowOpacity(WidgetTester t, String label) {
    final row = find
        .ancestor(of: find.text(label), matching: find.byType(NexioCard))
        .first;
    return t
        .widget<Opacity>(
          find.ancestor(of: row, matching: find.byType(Opacity)).first,
        )
        .opacity;
  }

  Future<void> tap(WidgetTester t, Finder item) async {
    await t.tap(item);
    await t.pumpAndSettle();
  }

  testWidgets('active card holds still while neighbours rise together', (
    t,
  ) async {
    await open(t);
    final active = find.text('默认课表');
    final pos = t.getTopLeft(active);
    expect(rowOpacity(t, 'Other'), 0);
    expect(rowOpacity(t, '默认文件夹'), 0);
    await t.pump(const Duration(milliseconds: 135));
    final opacity = rowOpacity(t, 'Other');
    expect(opacity, inExclusiveRange(0, 1));
    expect(rowOpacity(t, '默认文件夹'), opacity);
    expect(t.getTopLeft(active), pos);
    await t.pumpAndSettle();
    expect(rowOpacity(t, 'Other'), 1);
    expect(t.getTopLeft(active), pos);
    await close(t);
  });

  testWidgets('deleting two rows commits together before the last paint', (
    t,
  ) async {
    final model = await open(t);
    final kept = Schedule(name: 'Keep', folder: '');
    model.library.schedules.add(kept);
    model.changed();
    await t.pumpAndSettle();
    await t.longPress(find.text('默认课表'));
    await t.pumpAndSettle();
    await tap(t, find.text('Other'));
    await tap(t, find.text('删除'));
    await t.tap(find.text('删除').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 98));
    expect(model.library.schedules, [kept]);
    expect(model.schedule, same(kept));
    final alpha = rowOpacity(t, 'Other');
    expect(alpha, inExclusiveRange(0, 1));
    expect(rowOpacity(t, '默认课表'), alpha);
    expect(find.text('Other').hitTestable(), findsNothing);
    await t.pumpAndSettle();
    expect(find.text('Other'), findsNothing);
    expect(find.text('默认课表'), findsNothing);
    expect(find.text('Keep'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(model.schedule, same(kept));
    await close(t);
  });

  testWidgets(
    'duplicate names can be corrected and a renamed folder stays open',
    (t) async {
      final model = await open(t);
      model.library.folders.add('Archive');
      model.changed();
      await t.pumpAndSettle();
      Future<void> rename(
        String old,
        String duplicate,
        String warning,
        String next,
      ) async {
        await t.longPress(find.text(old));
        await t.pumpAndSettle();
        await tap(t, find.text('编辑'));
        final field = find.byType(TextFormField);
        await t.enterText(field, ' $duplicate ');
        await tap(t, find.text('确定'));
        expect(find.text(warning), findsOneWidget);
        await t.enterText(field, next);
        await tap(t, find.text('确定'));
        expect(field, findsNothing);
      }

      await rename('默认文件夹', 'Archive', '已存在同名文件夹', 'Current');
      expect(model.schedule.folder, 'Current');
      expect(find.text('默认课表'), findsOneWidget);
      await rename('默认课表', 'Other', '已存在同名课表', 'Spring');
      expect(model.schedule.name, 'Spring');
      await tap(t, find.text('移动'));
      await tap(t, find.text('移出文件夹，回到根目录'));
      expect(model.schedule.folder, isEmpty);
      expect(find.text('文件夹内暂无课表'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(button, findsOneWidget);
      expect(model.schedule.name, 'Spring');
      await close(t);
    },
  );

  testWidgets(
    'the week folds into the active card and opens from the new selection',
    (t) async {
      final model = await open(t);
      expect(clip, findsOneWidget);
      final first = t.getRect(clip);
      expect(first.height, inExclusiveRange(76, 780));
      await t.pump(const Duration(milliseconds: 185));
      final card = t.getRect(
        find
            .ancestor(of: find.text('默认课表'), matching: find.byType(NexioCard))
            .first,
      );
      expect((t.getRect(clip).center - card.center).distance, lessThan(5));
      await t.pumpAndSettle();
      expect(clip, findsNothing);
      final next = t.getCenter(find.text('Other'));
      await t.tap(find.text('Other'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 18));
      expect(model.schedule.name, 'Other');
      expect(clip, findsOneWidget);
      final small = t.getRect(clip);
      expect(small.contains(next), isTrue);
      final layers = find.descendant(of: clip, matching: find.byType(RawImage));
      expect(layers, findsNWidgets(2));
      expect(t.getRect(layers.first).topLeft, small.topLeft);
      final backdrop = find.descendant(
        of: clip,
        matching: find.byType(ColoredBox),
      );
      expect(t.widget<ColoredBox>(backdrop).color.a, 1);
      await t.pump(const Duration(milliseconds: 85));
      expect(t.getRect(clip).height, greaterThan(small.height));
      await t.pumpAndSettle();
      expect(page, findsNothing);
      expect(clip, findsNothing);
      expect(button, findsOneWidget);
      await close(t);
    },
  );

  testWidgets('back can reverse a partial fold without jumping', (t) async {
    await open(t);
    final frame = t.getRect(clip);
    await t.binding.handlePopRoute();
    await t.pump();
    expect(t.getRect(clip).height, closeTo(frame.height, 1));
    await t.pumpAndSettle();
    expect(page, findsNothing);
    expect(button, findsOneWidget);
    await close(t);
  });

  testWidgets('a collapsed destination returns without a stale picture', (
    t,
  ) async {
    await open(t);
    await t.pumpAndSettle();
    await t.tap(find.text('默认文件夹'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(clip, findsNothing);
    await t.pumpAndSettle();
    expect(button, findsOneWidget);
    await close(t);
  });

  testWidgets('a resize drops the old frame and finishes on the new layout', (
    t,
  ) async {
    await open(t);
    expect(clip, findsOneWidget);
    t.view.physicalSize = const Size(900, 600);
    await t.pump();
    expect(clip, findsNothing);
    await t.pumpAndSettle();
    expect(page, findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(clip, findsOneWidget);
    t.view.physicalSize = const Size(360, 780);
    await t.pump();
    expect(clip, findsNothing);
    await t.pumpAndSettle();
    expect(button, findsOneWidget);
    await close(t);
  });

  testWidgets('reduced motion skips both snapshots', (t) async {
    await open(t, reduce: true);
    expect(page, findsOneWidget);
    expect(clip, findsNothing);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 30));
    expect(page, findsNothing);
    expect(clip, findsNothing);
    await close(t);
  });
}
