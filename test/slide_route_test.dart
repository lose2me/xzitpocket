import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/window_corners.dart';

void main() {
  test('physical display corner order and density survive rotation', () {
    expect(WindowCorners.fromPixels(null, 3), BorderRadius.circular(20));
    final corners = WindowCorners.fromPixels([12, 60, 102, 0], 3);
    expect(corners.topLeft, const Radius.circular(4));
    expect(corners.topRight, const Radius.circular(20));
    expect(corners.bottomRight, const Radius.circular(34));
    expect(corners.bottomLeft, Radius.zero);
  });

  const home = Key('root'), second = Key('second'), third = Key('third');
  Widget panel(Key key) => SizedBox.expand(key: key);
  Future<void> show(
    WidgetTester t, {
    bool reduced = false,
    bool predictive = true,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppThemes.build({'predictive': predictive}, Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: panel(home),
      ),
    );
  }

  BuildContext context(WidgetTester t, Key key) => t.element(find.byKey(key));
  double x(WidgetTester t, Key key) => t.getTopLeft(find.byKey(key)).dx;

  for (final predictive in [true, false]) {
    testWidgets(
      'secondary route slides a full width with its parent (predictive $predictive)',
      (t) async {
        await show(t, predictive: predictive);
        final width = t.getSize(find.byKey(home)).width;
        final result = context(t, home).push<int>(panel(second));
        await t.pump();
        // Navigator lays out an entering route offstage for its first frame.
        await t.pump(const Duration(milliseconds: 1));
        expect(x(t, second), closeTo(width, .1));
        await t.pump(const Duration(milliseconds: 149));
        final quarter = NexioPageSlide.enterCurve.transform(.25);
        expect(x(t, second), closeTo(width * (1 - quarter), .1));
        expect(x(t, home), closeTo(-width * .24 * quarter, .1));
        await t.pump(const Duration(milliseconds: 450));
        await t.pumpAndSettle();
        expect(x(t, second), closeTo(0, .01));
        expect(find.byKey(home), findsNothing);
        final keep = context(t, second);
        final visit = keep.push<void>(panel(third));
        await t.pumpAndSettle();
        Navigator.pop(context(t, third));
        await t.pump();
        await t.pump(const Duration(milliseconds: 160));
        final half = NexioPageSlide.exitCurve.transform(.5);
        expect(x(t, third), closeTo(width * half, .1));
        expect(x(t, second), closeTo(-width * .24 * (1 - half), .1));
        await t.pump(const Duration(milliseconds: 160));
        await t.pumpAndSettle();
        await visit;
        expect(context(t, second), same(keep));
        Navigator.pop(context(t, second), 7);
        await t.pumpAndSettle();
        expect(await result, 7);
        expect(x(t, home), closeTo(0, .01));
      },
      variant: TargetPlatformVariant.mobile(),
    );
  }

  testWidgets(
    'quick back reverses at the visible position without resetting the parent',
    (t) async {
      await show(t);
      final entry = context(t, home).push<void>(panel(second));
      await t.pump();
      await t.pump(const Duration(milliseconds: 120));
      final a = x(t, home), b = x(t, second);
      Navigator.pop(context(t, second));
      await t.pump();
      expect(x(t, home), closeTo(a, .01));
      expect(x(t, second), closeTo(b, .01));
      await t.pump(const Duration(milliseconds: 70));
      expect(x(t, second), greaterThan(b));
      expect(x(t, home), greaterThan(a));
      await t.pumpAndSettle();
      await entry;
      expect(x(t, home), 0);
    },
  );

  testWidgets(
    'reduced motion shows a nested route immediately in both directions',
    (t) async {
      await show(t, reduced: true);
      final f = context(t, home).push<String>(panel(second));
      await t.pump();
      expect(x(t, second), 0);
      expect(ModalRoute.of(context(t, second))!.animation!.isCompleted, isTrue);
      Navigator.pop(context(t, second), 'saved');
      await t.pump();
      expect(x(t, home), 0);
      expect(await f, 'saved');
      await t.pumpAndSettle();
    },
  );

  testWidgets('Android predictive back cancels and commits a retained slide', (
    t,
  ) async {
    await show(t);
    final entry = context(t, home).push<void>(panel(second));
    await t.pumpAndSettle();
    final navigator = Navigator.of(context(t, second));
    Future<void> back(String event, [double? progress]) async {
      const channel = SystemChannels.backGesture;
      final data = channel.codec.encodeMethodCall(
        MethodCall(
          event,
          progress == null
              ? null
              : {
                  'swipeEdge': 0,
                  'progress': progress,
                  'touchOffset': [64.0 * progress, 200.0],
                },
        ),
      );
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        data,
        (_) {},
      );
      await t.pump();
    }

    for (final cancel in [true, false]) {
      await back('startBackGesture', 0);
      expect(navigator.userGestureInProgress, isTrue);
      await back('updateBackGestureProgress', .35);
      await t.pump(const Duration(milliseconds: 48));
      expect(
        ModalRoute.of(context(t, second))!.animation!.value,
        closeTo(.65, .002),
      );
      await back(cancel ? 'cancelBackGesture' : 'commitBackGesture');
      await t.pumpAndSettle();
      expect(navigator.userGestureInProgress, isFalse);
      expect(x(t, cancel ? second : home), closeTo(0, .001));
    }
    await entry;
  });

  testWidgets('iOS keeps edge swipe and returns to the same parent', (t) async {
    await show(t);
    final previous = context(t, home);
    final width = t.getSize(find.byKey(home)).width;
    final entry = previous.push<void>(panel(second));
    await t.pumpAndSettle();
    final drag = await t.startGesture(const Offset(1, 98));
    await drag.moveBy(const Offset(26, 0));
    await t.pump();
    await drag.moveBy(Offset(width * .6, 0));
    await t.pump();
    expect(Navigator.of(context(t, second)).userGestureInProgress, isTrue);
    expect(x(t, second), inInclusiveRange(width * .55, width * .75));
    await drag.up();
    await t.pumpAndSettle();
    expect(find.byKey(second), findsNothing);
    expect(context(t, home), same(previous));
    await entry;
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
