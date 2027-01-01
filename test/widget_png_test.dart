import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/widget_png.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'all widget blur radii match per-channel integer box averages',
    () async {
      // The largest kernels also reach beyond the short side of the crop.
      const width = 43, height = 29;
      final random = Random(34);
      final input = Uint8List.fromList(
        List.generate(width * height * 4, (_) => random.nextInt(256)),
      );

      Uint8List pass(Uint8List pixels, int radius, bool horizontal) {
        final result = Uint8List(pixels.length);
        for (var y = 0; y < height; y++) {
          for (var x = 0; x < width; x++) {
            final offset = (y * width + x) * 4;
            for (var channel = 0; channel < 3; channel++) {
              var sum = 0;
              for (var d = -radius; d <= radius; d++) {
                final col = horizontal ? (x + d).clamp(0, width - 1) : x;
                final row = horizontal ? y : (y + d).clamp(0, height - 1);
                sum += pixels[(row * width + col) * 4 + channel];
              }
              result[offset + channel] = sum ~/ (2 * radius + 1);
            }
            result[offset + 3] = 255;
          }
        }
        return result;
      }

      for (var radius = 2; radius <= 34; radius++) {
        var expected = input;
        for (var round = 0; round < 2; round++) {
          expected = pass(pass(expected, radius, true), radius, false);
        }
        final png = await encodeWidgetThumbnail(input, width, height, radius);
        final codec = await ui.instantiateImageCodec(png);
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        final data = await image.toByteData();
        image.dispose();
        expect(
          Uint8List.sublistView(data!),
          expected,
          reason: 'radius $radius',
        );
      }
    },
  );
}
