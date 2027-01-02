import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/drag_frames.dart';

void main() {
  testWidgets('only Android touch reserves one additional frame below 90 Hz', (
    t,
  ) async {
    final display = t.view.display;
    addTearDown(display.resetRefreshRate);
    final frames = DragFrames();
    await t.pumpWidget(
      Builder(
        builder: (context) => Listener(
          onPointerDown: (e) => frames.request(context, e),
          onPointerMove: (e) => frames.request(context, e),
          child: const ColoredBox(color: Color(0xff123456)),
        ),
      ),
    );
    final scheduler = t.binding;
    for (final hz in [60.0, 90.0, 120.0]) {
      display.refreshRate = hz;
      await t.pumpAndSettle();
      final active = defaultTargetPlatform == TargetPlatform.android && hz < 90;
      for (final kind in [
        PointerDeviceKind.stylus,
        PointerDeviceKind.mouse,
        PointerDeviceKind.touch,
      ]) {
        final gesture = await t.startGesture(const Offset(12, 12), kind: kind);
        final next = active && kind == PointerDeviceKind.touch;
        expect(
          scheduler.hasScheduledFrame,
          next,
          reason: 'on down at $hz Hz with $kind',
        );
        await gesture.moveBy(const Offset(0, 8));
        await gesture.moveBy(const Offset(0, 8));
        expect(scheduler.transientCallbackCount, next ? 1 : 0);
        await t.pump();
        expect(
          scheduler.hasScheduledFrame,
          next,
          reason: 'after moves at $hz Hz with $kind',
        );
        await gesture.cancel();
        expect(scheduler.transientCallbackCount, 0);
        await t.pump();
        expect(scheduler.hasScheduledFrame, isFalse);
      }
    }
  }, variant: TargetPlatformVariant.mobile());
}
