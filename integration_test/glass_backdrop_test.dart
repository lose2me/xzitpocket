import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'an expanded card keeps a mirrored, blurred backdrop to its edges',
    (t) async {
      final backdrop = NexioMorphBackdrop();
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 240,
                height: 120,
                child: backdrop.behind(
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 72,
                        child: ColoredBox(color: Colors.white),
                      ),
                      Expanded(child: ColoredBox(color: Colors.black)),
                    ],
                  ),
                  dark: false,
                ),
              ),
            ),
          ),
        ),
      );
      final navigator = Navigator.of(key.currentContext!);
      final route = PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => const SizedBox.shrink(),
      );
      navigator.push(route);
      backdrop.followCard(NexioCardMotion(route));
      await t.pumpAndSettle();
      final layer =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await layer.toImage();
      final pixels = (await image.toByteData())!;
      image.dispose();
      int red(int x) => pixels.getUint8((60 * 240 + x) * 4);
      expect(red(32), closeTo(255 * .68, 3));
      expect(red(1), closeTo(red(32), 3));
      // Scaling around the center moves the transition from 72 to 76.8.
      expect(red(72), inInclusiveRange(97, 156));
      expect(red(77), inInclusiveRange(65, 99));
      expect(red(84), inInclusiveRange(5, 54));
      expect(red(150), 0);
      navigator.pop();
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      backdrop.dispose();
    },
  );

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
  testWidgets(
    'wallpaper cards retain local and broad lighting when the lens is off',
    (tester) async {
      final key = GlobalKey();
      final marker = find.byKey(key);

      Future<List<int>> sample(
        Color base, {
        GlassMaterial material = GlassMaterial.soft,
        double blur = 5,
        double refraction = 5,
        Color? surround,
      }) async {
        late bool loading;
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 237,
                height: 321,
                child: GlassBackdrop(
                  revision: (base, surround),
                  usePyramid: true,
                  blur: blur,
                  background: ColoredBox(
                    color: surround ?? base,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 86,
                        child: ColoredBox(color: base),
                      ),
                    ),
                  ),
                  child: Center(
                    child: RepaintBoundary(
                      key: key,
                      child: SoftGlass(
                        card: true,
                        material: material,
                        blur: blur,
                        refraction: refraction,
                        useSharedBackdrop: true,
                        tint: Colors.transparent,
                        shadow: false,
                        rim: false,
                        child: Builder(
                          builder: (context) {
                            loading = GlassBackdrop.isLoadingOf(context);
                            return const SizedBox(width: 145, height: 126);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final layer = find.descendant(
          of: marker,
          matching: find.byType(BackdropFilter),
        );
        // No frame should sample the live backdrop while the GPU prepares
        // the wallpaper. A disabled filter alone does not imply readiness.
        for (var i = 0; i < 80 && loading; i++) {
          expect(tester.widget<BackdropFilter>(layer).enabled, isFalse);
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(loading, isFalse);
        expect(tester.widget<BackdropFilter>(layer).enabled, isFalse);
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(marker);
        final image = await boundary.toImage();
        try {
          final bytes = (await image.toByteData())!;
          final center =
              (image.width * (image.height ~/ 2) + image.width ~/ 2) * 4;
          expect(bytes.getUint8(center + 3), 255);
          return [for (var i = 0; i < 3; i++) bytes.getUint8(center + i)];
        } finally {
          image.dispose();
        }
      }

      // Reference centre values for uniform wallpapers. Both the normal
      // matrix fallback and a second application of it miss these values.
      const gray = Color(0xffababab);
      expect(await sample(gray), everyElement(closeTo(167, 4)));
      expect(
        await sample(gray, refraction: 0, blur: 0),
        everyElement(closeTo(167, 4)),
      );
      expect(
        await sample(const Color(0xff555555), material: GlassMaterial.liquid),
        everyElement(closeTo(88, 4)),
      );
      // Keep the centre unchanged and vary only distant pixels.
      final dim = await sample(gray, blur: 0, surround: Colors.black);
      final bright = await sample(gray, blur: 0, surround: Colors.white);
      expect(bright.first, greaterThan(dim.first + 15));
      final warm = await sample(const Color(0xffda583c));
      final cool = await sample(const Color(0xff3c58da));
      expect(warm.first, greaterThan(warm.last + 60));
      expect(cool.last, greaterThan(cool.first + 60));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
