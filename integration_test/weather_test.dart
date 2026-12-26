import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/weather.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'weather paints zero-mm rain and moving snow, then stops under a sheet',
    (t) async {
      await Strings.load();
      Json snapshot(int code) => {
        'city': '北京',
        'time': '2026-12-22 13:15',
        'utcOffset': 28800,
        'temp': '12',
        'code': code,
        'day': 1,
        'night': false,
        'rain': 0,
        'days': [
          {
            'date': '2026-12-22',
            'code': code,
            'low': 6,
            'high': 16,
            'sunrise': '07:12',
            'sunset': '17:24',
          },
        ],
        'air': {'aqi': 36, 'co': 900, 'coAqi': 10},
      };
      final m = AppModel(
        persistent: false,
        clock: () => DateTime.utc(2026, 12, 22, 5, 16),
        preferences: {'forecast': snapshot(61), 'haptic': false},
      );
      addTearDown(m.dispose);
      await t.pumpWidget(
        ModelScope(
          model: m,
          child: Strings(
            index: 0,
            child: MaterialApp(
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(disableAnimations: false),
                child: child!,
              ),
              home: const WeatherPage(),
            ),
          ),
        ),
      );
      final clock = t
          .widget<NexioFlowBackground>(find.byType(NexioFlowBackground))
          .seconds;

      Future<Uint8List> mask(String key) async {
        final f = find.byKey(ValueKey(key));
        final boundary = t
            .element(f)
            .findAncestorRenderObjectOfType<RenderRepaintBoundary>()!;
        final image = await boundary.toImage(pixelRatio: .75);
        try {
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          return bytes.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }

      for (final (code, key) in [(61, 'weather-rain'), (71, 'weather-ice')]) {
        m.put('forecast', snapshot(code));
        await t.pump();
        // Give the device clock and runtime effect a frame before capture.
        for (int i = 0; i < 12; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
        final a = await mask(key);
        await t.pump(const Duration(milliseconds: 230));
        final b = await mask(key);
        int visible = 0, changed = 0;
        for (int i = 3; i < a.length; i += 4) {
          if (a[i] != 0) visible++;
          if (a[i] != b[i]) changed++;
        }
        expect(visible, greaterThan(30), reason: '$key is empty');
        expect(changed, greaterThan(30), reason: '$key is static');
      }
      await t.tap(find.text('空气 36 优'));
      await t.pumpAndSettle();
      expect(find.text('0.9'), findsOneWidget);
      final stopped = clock.value;
      await t.pump(const Duration(milliseconds: 110));
      expect(clock.value, stopped);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
