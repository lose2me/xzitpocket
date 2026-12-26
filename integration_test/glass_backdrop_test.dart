import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'cached glass follows a scroll and a translating repaint boundary',
    (tester) async {
      expect(await GlassBackdrop.preload(), isNotNull);
      final key = GlobalKey();
      final scroll = ScrollController();
      final shift = ValueNotifier(0.0);
      addTearDown(scroll.dispose);
      addTearDown(shift.dispose);

      const red = Color(0xffff0000);
      const blue = Color(0xff0000ff);
      const yellow = Color(0xffffff00);
      const green = Color(0xff00ff00);

      Widget scene({
        bool swap = false,
        double height = 192,
        GlassMaterial material = GlassMaterial.soft,
      }) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 216,
            height: height,
            child: GlassBackdrop(
              motion: shift,
              revision: swap,
              blur: 5,
              background: Column(
                children: [
                  for (int row = 0; row < 2; row++)
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: ColoredBox(color: row == 0 ? red : blue),
                          ),
                          Expanded(
                            child: ColoredBox(
                              color: row == 0
                                  ? green
                                  : swap
                                  ? red
                                  : yellow,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              // Live filtering (or a failed capture) would pick up black.
              child: ColoredBox(
                color: Colors.black,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: SizedBox(
                    height: 390,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 16,
                          top: 116,
                          width: 64,
                          height: 56,
                          child: AnimatedBuilder(
                            animation: shift,
                            builder: (context, child) => Transform.translate(
                              offset: Offset(shift.value, 0),
                              child: child,
                            ),
                            child: RepaintBoundary(
                              key: key,
                              child: SoftGlass(
                                useSharedBackdrop: true,
                                blur: 5,
                                material: material,
                                tint: Colors.transparent,
                                rim: false,
                                shadow: false,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      Future<void> verify(Color expected) async {
        bool live() => tester
            .widgetList<BackdropFilter>(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(BackdropFilter),
              ),
            )
            .any((layer) => layer.enabled);
        await tester.pump();
        for (int i = 0; i < 80 && live(); i++) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(live(), isFalse, reason: 'background rendering did not finish');
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final argb = expected.toARGB32();
          for (final x in [50, 64, 78]) {
            final i = (56 * image.width + x) * 4;
            final actual = [for (int c = 0; c < 4; c++) data.getUint8(i + c)];
            for (int c = 0; c < 3; c++) {
              expect(
                actual[c],
                closeTo((argb >> (16 - 8 * c)) & 0xff, 12),
                reason:
                    'expected $expected at $x, got $actual, scroll ${scroll.offset}, shift ${shift.value}',
              );
            }
            expect(actual.last, 255);
          }
        } finally {
          image.dispose();
        }
      }

      await tester.pumpWidget(scene());
      await verify(blue);
      scroll.jumpTo(96);
      await verify(red);
      shift.value = 112;
      await verify(green);
      scroll.jumpTo(0);
      await verify(yellow);
      await tester.pumpWidget(scene(swap: true));
      await verify(red);
      await tester.pumpWidget(scene(swap: true, height: 376));
      await verify(green);
      for (final material in [GlassMaterial.liquid, GlassMaterial.frost]) {
        await tester.pumpWidget(
          scene(swap: true, height: 376, material: material),
        );
        await verify(green);
      }
      shift.value = 0;
      await verify(red);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
