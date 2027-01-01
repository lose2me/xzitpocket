import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/week_tiles.dart';

void main() {
  const slot = Rect.fromLTWH(24, 24, 100, 82);
  const id = ValueKey('lesson');
  int taps = 0, emptyTaps = 0;
  setUp(() {
    taps = emptyTaps = 0;
  });

  Future<void> showTiles(
    WidgetTester tester, {
    bool visible = true,
    bool inactive = false,
    bool band = false,
    bool reduce = false,
    bool settling = false,
    double shift = 0,
  }) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => emptyTaps++,
            ),
            WeekTiles(
              settling: settling,
              tiles: {
                if (visible)
                  id: WeekTile(
                    rect: slot.shift(Offset(shift, 0)),
                    inactive: inactive,
                    fadeOnly: band,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      child: const Text('实验课'),
                    ),
                  ),
              },
            ),
          ],
        ),
      ),
    ),
  );

  final label = find.text('实验课');
  final fade = find.ancestor(of: label, matching: find.byType(Opacity));
  double alpha(WidgetTester t) => t.widget<Opacity>(fade).opacity;

  testWidgets('initial layout, resizing and drag landing do not replay edits', (
    t,
  ) async {
    await showTiles(t);
    expect(fade, findsNothing);
    await showTiles(t, shift: 16);
    expect(fade, findsNothing);
    expect(t.getTopLeft(label), const Offset(40, 24));
    await showTiles(t, visible: false, settling: true);
    expect(label, findsNothing);
    await showTiles(t);
    expect(fade, findsNothing);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'course appears once, shifts up and gives up taps while leaving',
    (t) async {
      await showTiles(t, visible: false);
      await showTiles(t);
      expect(alpha(t), 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(alpha(t), inExclusiveRange(0, 1));
      expect(t.getCenter(label).dy, greaterThan(slot.center.dy));
      await t.pump(const Duration(milliseconds: 160));
      expect(alpha(t), 1);
      await t.pump(const Duration(milliseconds: 1));
      expect(t.binding.transientCallbackCount, 0);
      expect(t.getCenter(label), slot.center);
      await t.tapAt(slot.center);
      expect(taps, 1);
      await showTiles(t, visible: false);
      await t.pump(const Duration(milliseconds: 100));
      expect(alpha(t), inExclusiveRange(0, 1));
      await t.tapAt(slot.center);
      expect(emptyTaps, 1);
      expect(taps, 1);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 1));
      expect(label, findsNothing);
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('a special band reverses its fade in place without blurring', (
    t,
  ) async {
    await showTiles(t, band: true);
    await showTiles(t, band: true, visible: false);
    await t.pump(const Duration(milliseconds: 93));
    final partial = alpha(t);
    expect(partial, inExclusiveRange(0, 1));
    expect(t.getCenter(label), slot.center);
    expect(
      find.ancestor(of: label, matching: find.byType(ImageFiltered)),
      findsNothing,
    );
    await showTiles(t, band: true);
    expect(label, findsOneWidget);
    expect(alpha(t), closeTo(partial, .001));
    await t.pump(const Duration(milliseconds: 42));
    expect(alpha(t), greaterThan(partial));
    await t.pumpAndSettle();
    expect(label, findsOneWidget);
    await t.tapAt(slot.center);
    expect(taps, 1);
  });

  testWidgets('inactive changes replay, enabling reduced motion clears exits', (
    t,
  ) async {
    await showTiles(t);
    await showTiles(t, inactive: true);
    expect(alpha(t), 0);
    await t.pump(const Duration(milliseconds: 130));
    await showTiles(t, inactive: true);
    expect(alpha(t), inExclusiveRange(0, 1));
    await t.pumpAndSettle();
    await showTiles(t, visible: false);
    await t.pump(const Duration(milliseconds: 40));
    await showTiles(t, visible: false, reduce: true);
    expect(label, findsNothing);
    await showTiles(t, reduce: true);
    expect(fade, findsNothing);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('finishing an entrance keeps a tap already in progress', (
    t,
  ) async {
    await showTiles(t, visible: false);
    await showTiles(t);
    await t.pump(const Duration(milliseconds: 220));
    final gesture = await t.startGesture(slot.center);
    await t.pump(const Duration(milliseconds: 56));
    await t.pump();
    await gesture.up();
    expect(taps, 1);
    expect(t.binding.transientCallbackCount, 0);
    final pressed = await t.startGesture(slot.center);
    await showTiles(t, visible: false);
    await pressed.up();
    expect(taps, 1);
    await t.pumpAndSettle();
    expect(label, findsNothing);
  });

  testWidgets(
    'undo on the first frame leaves a single visible, tappable card',
    (t) async {
      await showTiles(t);
      await showTiles(t, visible: false);
      await showTiles(t);
      await t.pumpAndSettle();
      expect(label, findsOneWidget);
      await t.tapAt(slot.center);
      expect(taps, 1);
      expect(t.binding.transientCallbackCount, 0);
      await showTiles(t, visible: false);
      await t.pumpAndSettle();
      await showTiles(t);
      await showTiles(t, visible: false);
      await t.pumpAndSettle();
      expect(label, findsNothing);
      expect(t.binding.transientCallbackCount, 0);
    },
  );
}
