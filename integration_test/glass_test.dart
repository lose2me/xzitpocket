import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/ui/kit.dart';

/// Exercise the actual rendering engine: widget tests alone miss a flipped
/// texture, a full-screen sample offset or a lost blur pass on OpenGLES.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const action = RepaintBoundary(
    child: SoftGlass(
      control: GlassControl.action,
      tint: Color(0xb02172fa),
      child: SizedBox(width: double.infinity, height: 48),
    ),
  );

  Widget page(Widget body) => ColoredBox(
    color: Colors.white,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: body,
      ),
    ),
  );

  Future<void> checkEdges(
    WidgetTester tester,
    GlobalKey key, {
    double shift = 0,
  }) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(key),
    );
    final dpr = tester.view.devicePixelRatio;
    final image = await boundary.toImage(pixelRatio: dpr);
    try {
      final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final start = 32 + shift * (boundary.size.width - 64);
      for (final dx in [start + 24, boundary.size.width - 56]) {
        final i = ((image.height ~/ 2) * image.width + (dx * dpr).round()) * 4;
        expect(
          raw.getUint8(i + 2) - raw.getUint8(i),
          greaterThan(75),
          reason: 'page displacement $shift at $dx',
        );
      }
    } finally {
      image.dispose();
    }
  }

  testWidgets(
    'a retained page keeps the whole action tinted after sliding in',
    (tester) async {
      await SoftGlass.preload();
      final key = GlobalKey();
      final shift = ValueNotifier(1.0);
      addTearDown(shift.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: page(
              GlassMotion(
                motion: shift,
                child: ValueListenableBuilder(
                  valueListenable: shift,
                  builder: (_, x, child) => FractionalTranslation(
                    translation: Offset(x, 0),
                    child: child,
                  ),
                  child: action,
                ),
              ),
            ),
          ),
        ),
      );
      for (final x in [.25, 0.0]) {
        shift.value = x;
        await tester.pump();
        await checkEdges(tester, key, shift: x);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a retained page action follows nested push and return transitions',
    (tester) async {
      await SoftGlass.preload();
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(const {}, Brightness.light),
          builder: (_, child) => RepaintBoundary(key: key, child: child),
          home: const Text('first'),
        ),
      );
      final visit = tester.element(find.text('first')).push<void>(page(action));
      await tester.pumpAndSettle();
      await checkEdges(tester, key);
      final next = tester
          .element(find.byType(SoftGlass))
          .push<void>(const Text('third'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('third'))).pop();
      await tester.pumpAndSettle();
      await next;
      await checkEdges(tester, key);
      Navigator.of(tester.element(find.byType(SoftGlass))).pop();
      await tester.pumpAndSettle();
      await visit;
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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
  testWidgets('dark summary cards stay distinct over a black timetable', (
    t,
  ) async {
    final key = GlobalKey();
    for (final material in [
      GlassMaterial.soft,
      GlassMaterial.liquid,
      GlassMaterial.frost,
    ]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: Colors.black,
                child: SoftGlass(
                  card: true,
                  material: material,
                  blur: 6,
                  radius: 22,
                  tint: const Color(0x6b000000),
                  shadow: false,
                  child: const SizedBox(width: 180, height: 64),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final frame = await box.toImage();
      final data = (await frame.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final center = ((frame.height ~/ 2) * frame.width + frame.width ~/ 2) * 4;
      final rgb = [for (int i = 0; i < 3; i++) data.getUint8(center + i)];
      frame.dispose();
      final expected = material == GlassMaterial.liquid ? 5 : 17;
      expect(rgb, everyElement(closeTo(expected, 3)), reason: material.name);
    }
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'floating controls apply the live material and outer shadow once',
    (tester) async {
      final program = await SoftGlass.preload();
      final key = GlobalKey();
      for (final (material, dark, color) in [
        (GlassMaterial.soft, false, [255, 176, 160]),
        (GlassMaterial.soft, true, [145, 53, 37]),
        (GlassMaterial.liquid, false, [243, 179, 165]),
        (GlassMaterial.liquid, true, [128, 58, 42]),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Center(
              child: RepaintBoundary(
                key: key,
                child: ColoredBox(
                  color: const Color(0xffda583c),
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: SoftGlass(
                      material: material,
                      control: GlassControl.bar,
                      child: const SizedBox(width: 152, height: 56),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(key),
        );
        final image = await boundary.toImage(
          pixelRatio: View.of(key.currentContext!).devicePixelRatio,
        );
        try {
          final raw = (await image.toByteData())!;
          final center =
              (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
          expect(raw.getUint8(center + 3), 255);
          final scale = image.height / 128;
          int backgroundRed(double y) => raw.getUint8(
            ((y * scale).round() * image.width + image.width ~/ 2) * 4,
          );
          expect(backgroundRed(1), closeTo(218, 2));
          expect(backgroundRed(33), lessThan(216));
          expect(backgroundRed(95), lessThan(backgroundRed(33)));
          // The centre is independent of the shape and blur on a flat field.
          // A second tint or a shadow underneath the lens changes its colour.
          if (program != null) {
            for (int i = 0; i < 3; i++) {
              expect(
                raw.getUint8(center + i),
                closeTo(color[i], 5),
                reason: '$material dark=$dark channel=$i',
              );
            }
          } else {
            expect(raw.getUint8(center), greaterThan(raw.getUint8(center + 2)));
          }
        } finally {
          image.dispose();
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('toolbar shadows stay centered outside the 42 dp button', (
    tester,
  ) async {
    final key = GlobalKey();
    await SoftGlass.preload();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: const ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(36),
                child: SoftGlass(
                  control: GlassControl.toolbar,
                  radius: 24,
                  child: SizedBox.square(dimension: 42),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(key),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData())!;
      int red(int x, int y) => data.getUint8((y * image.width + x) * 4);
      final center = image.width ~/ 2;
      final near = red(center, 65);
      expect(near, inInclusiveRange(240, 249));
      expect(red(center, image.height - 66), closeTo(near, 1));
      expect(red(65, center), closeTo(near, 1));
      expect(red(image.width - 66, center), closeTo(near, 1));
      expect(red(center, 3), 255);
    } finally {
      image.dispose();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets(
      'the blue return button keeps its fill after springing up (scale=$scale)',
      (tester) async {
        await SoftGlass.preload();
        final key = GlobalKey();
        Widget page(bool visible) => MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: Colors.white,
              child: Center(
                child: Transform.scale(
                  scale: scale,
                  child: GlassBud(
                    visible: visible,
                    material: GlassMaterial.liquid,
                    size: const Size(76, 44),
                    accent: const Color(0xff0066ff),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpWidget(page(false));
        await tester.pumpWidget(page(true));
        await tester.pumpAndSettle(const Duration(milliseconds: 16));
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(key),
        );
        final ratio = View.of(key.currentContext!).devicePixelRatio;
        final image = await boundary.toImage(pixelRatio: ratio);
        try {
          final raw = (await image.toByteData())!;
          // A retained filter can keep using the small, low entry position even
          // after its label has settled. Sample both halves of the resting lens.
          for (final offset in [-12, 12]) {
            final y = image.height ~/ 2 + (ratio * offset * scale).round();
            final pixel = (y * image.width + image.width ~/ 2) * 4;
            expect(
              raw.getUint8(pixel + 2) - raw.getUint8(pixel),
              greaterThan(100),
            );
          }
        } finally {
          image.dispose();
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  // A settings morph or a tab may repaint independently while its filter
  // still receives the full screen. Also exercise local offscreen captures.
  Widget capture(GlobalKey key, bool isolated, Widget child) => isolated
      ? RepaintBoundary(
          key: key,
          child: Center(child: child),
        )
      : Center(
          child: RepaintBoundary(key: key, child: child),
        );
  Widget layer(bool isolated, Widget child) =>
      isolated ? RepaintBoundary(child: child) : child;

  for (final material in [GlassMaterial.soft, GlassMaterial.liquid]) {
    for (final (inset, isolated) in [
      (0.0, false),
      (56.0, false),
      (56.0, true),
    ]) {
      testWidgets(
        '$material samples its own lens depth at the edge and preserves the center (inset=$inset, isolated=$isolated)',
        (tester) async {
          final program = await SoftGlass.preload();
          if (ui.ImageFilter.isShaderFilterSupported) {
            expect(program, isNotNull);
          }
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: capture(
                  key,
                  isolated,
                  Padding(
                    padding: EdgeInsets.all(inset),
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
                          const Positioned(
                            left: 23,
                            width: 25,
                            top: 0,
                            bottom: 0,
                            child: ColoredBox(color: Color(0xff00ff00)),
                          ),
                          layer(
                            isolated,
                            SoftGlass(
                              radius: 30,
                              blur: 0,
                              refraction: 16,
                              tint: Colors.transparent,
                              rim: false,
                              shadow: false,
                              material: material,
                              child: const SizedBox.expand(),
                            ),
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
          final ratio = View.of(key.currentContext!).devicePixelRatio;
          final image = await boundary.toImage(pixelRatio: ratio);
          addTearDown(image.dispose);
          final raw = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int sample(double x, int channel) => raw.getUint8(
            ((image.height ~/ 2) * image.width +
                        (image.width / 2 + (x - 72) * ratio).round()) *
                    4 +
                channel,
          );
          expect(sample(73, 0), greaterThan(238));
          expect(sample(83, 2), greaterThan(238));
          expect(
            sample(
              2,
              program == null
                  ? 0
                  : material == GlassMaterial.liquid
                  ? 1
                  : 2,
            ),
            greaterThan(200),
            reason:
                'edge channels for $material: ${[for (int c = 0; c < 3; c++) sample(2, c)]}',
          );
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
  for (final style in [
    ProgressiveBlurStyle.coui,
    ProgressiveBlurStyle.radial,
  ]) {
    for (final (horizontal, reverse, fadeStart, inset, isolated) in [
      for (final x in [false, true])
        for (final y in [false, true]) (x, y, 0.0, null, false),
      (false, false, .7, null, false),
      // A clipped header may receive the entire underlying render target.
      (false, false, .0, 0.0, false),
      (false, true, .0, 112.0, false),
      (false, true, .0, 112.0, true),
    ]) {
      testWidgets(
        '$style preserves the clear edge and orientation (reverse=$reverse, horizontal=$horizontal, fadeStart=$fadeStart, inset=$inset, isolated=$isolated)',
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
          final height = inset == null ? 160.0 : 420.0;
          Widget strip(Widget child) => Positioned(
            left: 0,
            right: 0,
            top: inset ?? 0,
            height: 160,
            child: child,
          );
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: capture(
                  key,
                  isolated,
                  SizedBox(
                    width: 192,
                    height: height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: Color(0xff00ff00)),
                        strip(
                          Column(
                            children: [
                              stripes(const Color(0xffff0000)),
                              stripes(const Color(0xff0000ff)),
                            ],
                          ),
                        ),
                        strip(
                          layer(
                            isolated,
                            ProgressiveBlur(
                              style: style,
                              reverse: reverse,
                              fadeStart: fadeStart,
                              sigma: style == ProgressiveBlurStyle.radial
                                  ? 5.4
                                  : 6.2,
                              tintOpacity: 0,
                              bands: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          // A preloaded filter must be active on this very first frame.
          if (program != null) {
            expect(
              find.descendant(
                of: find.byType(ProgressiveBlur),
                matching: find.byType(BackdropFilter),
              ),
              findsOneWidget,
            );
          }
          await tester.pumpAndSettle();
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final ratio = View.of(key.currentContext!).devicePixelRatio;
          final image = await boundary.toImage(pixelRatio: ratio);
          addTearDown(image.dispose);
          final raw = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int channel(int x, int y, int c) {
            final px = (image.width / 2 + (x - 96) * ratio).round();
            final py =
                (image.height / 2 + ((inset ?? 0) + y - height / 2) * ratio)
                    .round();
            return raw.getUint8((py * image.width + px) * 4 + c);
          }

          // A weekday label sits near 70% of a two-row header. The
          // course behind it must not reappear until the clear edge.
          for (final (y, strong) in [
            (12, !reverse),
            if (fadeStart > 0) (112, true),
            (fadeStart > 0 ? 156 : 147, reverse),
          ]) {
            final top = y < 80;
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
                expect(contrast, lessThan(70), reason: 'missing blur at $x,$y');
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
