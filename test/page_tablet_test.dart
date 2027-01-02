import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/transfer.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  testWidgets(
    'document titles and insets follow the active window through repeated resizes',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture();
      addTearDown(model.dispose);
      const item = Key('first');
      await show(
        t,
        model,
        const PageShell('桌面小部件', children: [SizedBox(key: item, height: 55)]),
      );
      await t.pumpAndSettle();
      final page = t.element(find.byType(PageShell));
      for (final w in [390.0, 599.0, 600.0, 800.0, 980.0, 360.0]) {
        t.view.physicalSize = Size(w, 880);
        await t.pumpAndSettle();
        final bar = t.widget<SliverAppBar>(find.byType(SliverAppBar));
        final tablet = w >= 600;
        expect(t.element(find.byType(PageShell)), same(page));
        expect(
          bar.expandedHeight,
          PageShell.toolbarHeight + (tablet ? 0 : 43.5),
        );
        final first = t.getRect(find.byKey(item));
        final extra = w > 840 ? (w - 840) / 2 : 0;
        expect(first.left, closeTo(extra + (tablet ? 20 : 16), .01));
        expect(
          first.top,
          closeTo(PageShell.toolbarHeight + (tablet ? 24 : 55.5), .01),
        );
        if (tablet) {
          expect(t.getCenter(find.text('桌面小部件')).dx, closeTo(w / 2, 1));
        }
      }
      await close(t);
    },
  );

  testWidgets(
    'a tablet search starts flush with the list and keeps room for the first card',
    (t) async {
      setup(t, const Size(800, 1024));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const SettingsPage());
      await t.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-search'));
      final first = find.text('课表管理');
      expect(t.getTopLeft(field).dx, closeTo(20, 1));
      expect(
        t.getTopLeft(first).dy - t.getBottomLeft(field).dy,
        greaterThanOrEqualTo(36),
      );
      await t.tap(field);
      await t.pumpAndSettle();
      await t.enterText(find.byType(EditableText), '课表');
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(field).dy,
        greaterThanOrEqualTo(PageShell.toolbarHeight),
      );
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets('theme swatches fill a tablet and scale down in a short window', (
    t,
  ) async {
    setup(t, const Size(800, 1024));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const Preferences());
    await t.pumpAndSettle();
    final images = find.descendant(
      of: find.byType(Preferences),
      matching: find.byType(Image),
    );
    expect(t.getSize(images.first).width, closeTo(370, 4));
    t.view.physicalSize = const Size(780, 360);
    await t.pumpAndSettle();
    expect(t.getSize(images.first).width, lessThanOrEqualTo(210));
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('window changes preserve an independent vertical scroll offset', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final model = fixture();
    addTearDown(model.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await show(
      t,
      model,
      PageShell(
        '设置',
        scrollController: scroll,
        children: const [SizedBox(height: 2600)],
      ),
    );
    await t.pumpAndSettle();
    scroll.jumpTo(420);
    for (final size in [const Size(800, 1024), const Size(360, 780)]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(scroll.offset, closeTo(420, 1));
      expect(t.takeException(), isNull);
    }
    await close(t);
  });

  testWidgets(
    'a tall tablet title stays clear of the pinned transfer tabs in either orientation',
    (t) async {
      setup(t, const Size(800, 1024));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const TransferPage(), scale: 1.6);
      for (final size in [
        const Size(800, 1024),
        const Size(960, 600),
        const Size(780, 360),
      ]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        final title = t.getRect(find.text('导入导出'));
        final first = t.getRect(find.text('导入').hitTestable());
        expect(title.bottom, lessThanOrEqualTo(first.top));
        expect(title.top, greaterThanOrEqualTo(0));
        expect(t.takeException(), isNull);
      }
      await t.tap(find.text('导出').hitTestable());
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(360, 780);
      await t.pumpAndSettle();
      expect(find.text('选择课表').hitTestable(), findsOneWidget);
      expect(find.text('导入导出'), findsOneWidget);
      await close(t);
    },
  );
}
