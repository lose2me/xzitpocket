import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/welcome/backdrop.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the welcome shader renders a steady, upright wordmark with motion disabled',
    (tester) async {
      final picture = GlobalKey();
      for (final code in ['zh', 'en', 'tw', 'hk', 'jp']) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 320,
                  height: 520,
                  child: MediaQuery(
                    data: const MediaQueryData(
                      size: Size(320, 520),
                      devicePixelRatio: 2,
                      disableAnimations: true,
                    ),
                    child: RepaintBoundary(
                      key: picture,
                      child: WelcomeBackdrop(
                        key: ValueKey(code),
                        code: code,
                        label: 'Nexio',
                        buttonBottom: 84,
                        diameter: 0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final loaded = find.byKey(const ValueKey('welcome-shader'));
        for (int i = 0; loaded.evaluate().isEmpty && i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(
          loaded,
          findsOneWidget,
          reason: '$code must load both wordmark textures',
        );
        await tester.pumpAndSettle();
        final boundary =
            picture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        try {
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int rgb(int x, int y, int channel) =>
              pixels.getUint8(4 * (image.width * y + x) + channel);
          expect(image.width, 320);
          expect(image.height, 520);
          // The first palette is blue, with a brighter fade toward the bottom.
          expect(
            rgb(160, 125, 2) - rgb(160, 125, 0),
            greaterThan(20),
            reason: code,
          );
          expect(rgb(160, 496, 0), greaterThan(225));
          int white = 0, background = 0;
          for (int y = 191; y <= 236; y++) {
            for (int x = 99; x < 237; x++) {
              if (rgb(x, y, 0) > 246 &&
                  rgb(x, y, 1) > 246 &&
                  rgb(x, y, 2) > 246) {
                white++;
              }
              if (rgb(x, y, 0) < 235) background++;
            }
          }
          expect(
            white,
            greaterThan(115),
            reason: 'missing or flipped logo $code',
          );
          expect(background, greaterThan(1600), reason: 'missing field $code');
        } finally {
          image.dispose();
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
