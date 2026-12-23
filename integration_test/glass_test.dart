import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/kit.dart';

/// Exercise the actual rendering engine: widget tests alone miss a flipped
/// texture, a full-screen sample offset or a lost blur pass on OpenGLES.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('capsule neck joins only nearby edges and mixes both tints', (
    tester,
  ) async {
    expect(await GlassMelt.preload(), isNotNull);
    final key = GlobalKey();
    Future<void> check(double gap, bool connected) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox(
                  width: 180,
                  height: 120,
                  child: Stack(
                    children: [
                      GlassMelt(
                        first: const Rect.fromLTWH(40, 12, 80, 40),
                        second: Rect.fromLTWH(24, 52 + gap, 132, 52),
                        firstTint: const Color(0xffff0000),
                        secondTint: const Color(0xff0000ff),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      try {
        final raw = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        int channel(int x, int i) =>
            raw.getUint8(((104 + gap.toInt()) * image.width + x * 2) * 4 + i);
        for (final c in [0, 2]) {
          expect(
            channel(84, c),
            connected ? greaterThan(70) : lessThan(15),
            reason: 'missing color $c at distance $gap',
          );
          expect(
            channel(38, c),
            lessThan(15),
            reason: 'paint outside of the two capsules',
          );
        }
      } finally {
        image.dispose();
      }
    }

    await check(4, true);
    await check(9, false);
    await check(-2, false);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'independent glass surfaces preserve orientation and blur stripes',
    (tester) async {
      await SoftGlass.preload();
      final key = GlobalKey();
      Widget sample(Color ink) => SizedBox(
        width: 112,
        height: 96,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Row(
              children: [
                for (int i = 0; i < 28; i++)
                  Expanded(
                    child: ColoredBox(
                      color: i.isEven ? ink : Colors.white,
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
            const Positioned.fill(
              top: 6,
              bottom: 6,
              left: 6,
              right: 6,
              child: SoftGlass(
                blur: 5,
                refraction: 8,
                radius: 18,
                tint: Colors.transparent,
                shadow: false,
                child: SizedBox.expand(),
              ),
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    sample(const Color(0xffff0000)),
                    sample(const Color(0xff0000ff)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      addTearDown(image.dispose);
      final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int channel(int x, int y, int i) =>
          raw.getUint8((y * image.width + x) * 4 + i);
      for (final index in [0, 1]) {
        final y = (index * 96 + 48) * 2;
        for (int x = 70; x < 154; x += 2) {
          expect(channel(x, y, 3), 255);
          expect(
            channel(x, y, 2 * index),
            greaterThan(240),
            reason: 'wrong backdrop at ($x,$y)',
          );
          expect(
            channel(x, y, 1),
            inInclusiveRange(80, 210),
            reason: 'unblurred stripe at ($x,$y)',
          );
          expect(
            channel(x, y, 2 - 2 * index),
            inInclusiveRange(80, 210),
            reason: 'upside-down backdrop at ($x,$y)',
          );
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'glass refracts an edge without blurring the center at zero blur',
    (tester) async {
      final program = await SoftGlass.preload();
      if (ui.ImageFilter.isShaderFilterSupported) expect(program, isNotNull);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 144,
                  height: 112,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Color(0xff0000ff)),
                      for (final left in [0.0, 70.0])
                        Positioned(
                          left: left,
                          top: 0,
                          bottom: 0,
                          width: 7,
                          child: const ColoredBox(color: Color(0xffff0000)),
                        ),
                      const SoftGlass(
                        radius: 30,
                        blur: 0,
                        refraction: 16,
                        tint: Colors.transparent,
                        rim: false,
                        shadow: false,
                        material: GlassMaterial.soft,
                        child: SizedBox.expand(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: View.of(key.currentContext!).devicePixelRatio,
      );
      addTearDown(image.dispose);
      final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int sample(double x, int channel) => raw.getUint8(
        ((image.height ~/ 2) * image.width + (x * image.width / 144).round()) *
                4 +
            channel,
      );
      expect(sample(73, 0), greaterThan(238));
      expect(sample(83, 2), greaterThan(238));
      expect(
        sample(2, program == null ? 0 : 2),
        greaterThan(200),
        reason: 'missing edge refraction',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  for (final style in [
    ProgressiveBlurStyle.coui,
    ProgressiveBlurStyle.radial,
  ]) {
    for (final horizontal in [false, true]) {
      for (final reverse in [false, true]) {
        testWidgets(
          '$style preserves the clear edge and orientation (reverse=$reverse, horizontal=$horizontal)',
          (tester) async {
            final program = await ProgressiveBlur.preload(style: style);
            if (ui.ImageFilter.isShaderFilterSupported) {
              expect(program, isNotNull);
            }
            final key = GlobalKey();
            Widget stripes(Color color) => Expanded(
              child: Flex(
                direction: horizontal ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < (horizontal ? 16 : 32); i++)
                    Expanded(
                      child: ColoredBox(color: i.isEven ? color : Colors.white),
                    ),
                ],
              ),
            );
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: Center(
                    child: RepaintBoundary(
                      key: key,
                      child: SizedBox(
                        width: 192,
                        height: 160,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Column(
                              children: [
                                stripes(const Color(0xffff0000)),
                                stripes(const Color(0xff0000ff)),
                              ],
                            ),
                            ProgressiveBlur(
                              style: style,
                              reverse: reverse,
                              sigma: style == ProgressiveBlurStyle.radial
                                  ? 5.4
                                  : 6.2,
                              tintOpacity: 0,
                              bands: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(
              pixelRatio: View.of(key.currentContext!).devicePixelRatio,
            );
            addTearDown(image.dispose);
            final raw = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            int channel(int x, int y, int c) {
              final px = (x * image.width / 192).round();
              final py = (y * image.height / 160).round();
              return raw.getUint8((py * image.width + px) * 4 + c);
            }

            for (final top in [false, true]) {
              final y = top ? 12 : 147;
              final strong = top != reverse;
              for (int i = 6; i <= 24; i += 2) {
                final x = 6 * i + 3;
                expect(
                  channel(x, y, top ? 0 : 2),
                  greaterThan(235),
                  reason: 'wrong surface at $x,$y',
                );
                final contrast =
                    ((horizontal
                                ? channel(x, top ? 17 : 142, 1)
                                : channel(x + 6, y, 1)) -
                            channel(x, y, 1))
                        .abs();
                if (strong) {
                  expect(
                    contrast,
                    lessThan(70),
                    reason: 'missing blur at $x,$y',
                  );
                } else {
                  expect(
                    contrast,
                    greaterThan(185),
                    reason: 'blur leaked at $x,$y',
                  );
                }
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          },
        );
      }
    }
  }
}
