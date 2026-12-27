import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/data/local_images.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/ui/wallpaper_image.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('wallpaper cache', () {
    late File file;
    late File pixels;
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('wallpaper-');
      file = File('${dir.path}/wallpaper-${newId()}.img');
      pixels = LocalImages.pixels(file);
      addTearDown(() async {
        await dir.delete(recursive: true);
        if (await pixels.exists()) await pixels.delete();
      });
    });

    testWidgets(
      'mapped wallpaper survives repeated evictions and a truncated copy',
      (t) async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const Color(0xff128f57), BlendMode.src);
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 600, 1200),
          Paint()..color = const Color(0xffeb812b),
        );
        final picture = recorder.endRecording();
        final source = await picture.toImage(2400, 1200);
        final png = await source.toByteData(format: ui.ImageByteFormat.png);
        source.dispose();
        picture.dispose();
        await file.writeAsBytes(png!.buffer.asUint8List());
        final provider = WallpaperImage.provider(file, 2);

        Future<void> load() async {
          final stream = provider.resolve(ImageConfiguration.empty);
          final frame = Completer<ImageInfo>();
          final listener = ImageStreamListener(
            (info, _) => frame.complete(info),
            onError: frame.completeError,
          );
          stream.addListener(listener);
          final info = await frame.future;
          stream.removeListener(listener);
          await provider.evict();
          try {
            final image = info.image;
            expect((image.width, image.height), (1920, 960));
            final bytes = await image.toByteData();
            expect(bytes!.getUint32(4 * 120), 0xeb812bff);
            expect(bytes.getUint32(4 * 1280), 0x128f57ff);
          } finally {
            info.dispose();
          }
        }

        Future<void> written() async {
          for (var i = 0; i < 100; i++) {
            if ((await pixels.stat()).size == 1920 * 960 * 4) return;
            await t.pump(const Duration(milliseconds: 40));
          }
          fail('Decoded wallpaper was not cached');
        }

        await load();
        await written();
        for (var i = 0; i < 4; i++) {
          await load();
        }
        await pixels.writeAsBytes([0, 0, 0]);
        await load();
        await written();
        await load();
      },
    );

    testWidgets('two-frame wallpapers keep animating without a static copy', (
      t,
    ) async {
      // Two 3×1 solid frames, red then green.
      await file.writeAsBytes(
        base64Decode(
          'R0lGODlhAwABAIEAAOEAAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQABgAA'
          'ACwAAAAAAwABAAAIBQABCAwIACH5BAEGAAEALAAAAAADAAEAgQDgAAAAAAAAAAAAAAgFAAEIDAgAOw==',
        ),
      );
      final provider = WallpaperImage.provider(file, 3);
      final frames = <ImageInfo>[];
      final stream = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((info, _) => frames.add(info));
      stream.addListener(listener);
      try {
        for (var i = 0; i < 100 && frames.length < 2; i++) {
          await t.pump(const Duration(milliseconds: 30));
        }
        expect(frames.length, greaterThanOrEqualTo(2));
        final a = await frames.first.image.toByteData();
        final b = await frames[1].image.toByteData();
        expect(a!.getUint8(0), greaterThan(a.getUint8(1)));
        expect(b!.getUint8(1), greaterThan(b.getUint8(0)));
        expect(await pixels.exists(), isFalse);
      } finally {
        stream.removeListener(listener);
        await provider.evict();
        for (final frame in frames) {
          frame.dispose();
        }
      }
    });
  });
}
