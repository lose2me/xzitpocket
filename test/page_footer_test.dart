import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  testWidgets(
    'floating actions reserve their measured height when they grow and shrink',
    (t) async {
      setup(t, const Size(360, 780));
      final height = ValueNotifier<double>(50);
      addTearDown(height.dispose);
      final model = fixture();
      addTearDown(model.dispose);
      const last = Key('last');
      const action = Key('action');
      await show(
        t,
        model,
        PageShell(
          '备份与同步',
          floatingBottom: true,
          bottom: ValueListenableBuilder<double>(
            valueListenable: height,
            builder: (_, value, _) =>
                SizedBox(key: action, height: value, width: 220),
          ),
          children: const [
            SizedBox(height: 900),
            SizedBox(key: last, height: 52),
          ],
        ),
      );
      Future<double> gapAfterLast() async {
        await t.pumpAndSettle();
        await t.drag(find.byType(CustomScrollView), const Offset(0, -800));
        await t.pumpAndSettle();
        return t.getTopLeft(find.byKey(action)).dy -
            t.getBottomLeft(find.byKey(last)).dy;
      }

      final initial = await gapAfterLast();
      expect(initial, greaterThanOrEqualTo(0));
      height.value = 118;
      expect(await gapAfterLast(), greaterThanOrEqualTo(0));
      height.value = 50;
      expect(await gapAfterLast(), closeTo(initial, .01));
      await close(t);
    },
  );

  for (final inset in [0.0, 24.0, 48.0]) {
    testWidgets('page spacing counts the $inset system inset once', (t) async {
      setup(t, const Size(360, 780));
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      final model = fixture();
      addTearDown(model.dispose);
      const last = Key('last item');
      for (final clearance in <double?>[null, 132, 60]) {
        final hasAction = clearance != 60;
        await show(
          t,
          model,
          PageShell(
            '测试',
            key: ValueKey(clearance),
            floatingBottom: hasAction,
            contentBottom: clearance,
            bottom: hasAction ? const SizedBox(height: 50) : null,
            children: const [
              SizedBox(height: 1020),
              SizedBox(key: last, height: 48),
            ],
          ),
        );
        await t.pumpAndSettle();
        await t.drag(find.byType(CustomScrollView), const Offset(0, -850));
        await t.pumpAndSettle();
        expect(
          780 - t.getBottomLeft(find.byKey(last)).dy,
          closeTo(clearance ?? 120, .01),
          reason: 'requested $clearance',
        );
      }
      await close(t);
    });

    testWidgets(
      'wrapped actions clear the last row with a $inset bottom inset',
      (t) async {
        setup(t, const Size(320, 640));
        t.view.padding = FakeViewPadding(bottom: inset);
        t.view.viewPadding = FakeViewPadding(bottom: inset);
        final model = fixture(language: 4);
        addTearDown(model.dispose);
        const last = Key('last');
        const action = Key('action');
        await show(
          t,
          model,
          PageShell(
            '桌面小部件',
            floatingBottom: true,
            bottom: NexioButton(
              'Add to Home Screen',
              key: action,
              onPressed: () {},
            ),
            children: const [
              SizedBox(height: 940),
              SizedBox(key: last, height: 55),
            ],
          ),
          scale: 1.9,
        );
        await t.drag(find.byType(CustomScrollView), const Offset(0, -920));
        await t.pumpAndSettle();
        final footer = t.getRect(find.byKey(action));
        expect(footer.height, greaterThan(70));
        expect(
          t.getBottomLeft(find.byKey(last)).dy,
          lessThanOrEqualTo(footer.top),
        );
        expect(footer.bottom, lessThanOrEqualTo(640 - inset));
        await close(t);
      },
    );
  }
}
