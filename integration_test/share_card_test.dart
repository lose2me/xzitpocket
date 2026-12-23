import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/share_card.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('share card draws the code, expiry and QR without sending data', (
    tester,
  ) async {
    await Strings.load();
    final png = await shareCard('NEXT1234', 15);
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    codec.dispose();
    final image = frame.image;
    expect(image.width, 1417);
    expect(image.height, 1417);
    final data = await image.toByteData();
    image.dispose();
    final pixels = Uint8List.sublistView(data!);
    int ink(int x0, int y0, int x1, int y1) {
      int count = 0;
      for (int y = y0; y < y1; y++) {
        for (int x = x0; x < x1; x++) {
          if (pixels[(y * 1417 + x) * 4] < 150) count++;
        }
      }
      return count;
    }

    expect(ink(121, 605, 1296, 779), greaterThan(1500));
    expect(ink(120, 787, 1260, 893), greaterThan(500));
    expect(ink(854, 900, 1300, 1360), greaterThan(20000));
    expect(ink(0, 605, 120, 779), 0);
    expect(ink(1298, 605, 1417, 779), 0);
  });
}
