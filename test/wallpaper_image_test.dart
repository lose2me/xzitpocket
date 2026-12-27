import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/local_images.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/ui/wallpaper_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late File photo;
  late File cache;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('photo-');
    photo = File('${dir.path}/wallpaper-${newId()}.img');
    cache = LocalImages.pixels(photo);
    addTearDown(() async {
      await dir.delete(recursive: true);
      if (await cache.exists()) await cache.delete();
    });
  });

  Future<void> createPhoto(int w, int h) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xff2a76a1), BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    await photo.writeAsBytes(bytes!.buffer.asUint8List());
  }

  Future<(int, int, int)> load(double aspect, {bool preview = false}) async {
    final provider = WallpaperImage.provider(photo, aspect, preview: preview);
    final result = Completer<ImageInfo>();
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) => result.complete(info),
      onError: result.completeError,
    );
    stream.addListener(listener);
    try {
      final info = await result.future;
      final image = info.image;
      final bytes = await image.toByteData();
      final value = (image.width, image.height, bytes!.getUint32(0));
      info.dispose();
      return value;
    } finally {
      stream.removeListener(listener);
      await provider.evict();
    }
  }

  for (final portrait in [true, false]) {
    test(
      'static wallpaper keeps its shape and pixels across cold reads (portrait=$portrait)',
      () async {
        final width = portrait ? 384 : 2304;
        final height = portrait ? 2304 : 384;
        final aspect = width / height;
        await createPhoto(width, height);
        final expected = (
          portrait ? 320 : 1920,
          portrait ? 1920 : 320,
          0x2a76a1ff,
        );
        expect(await load(aspect, preview: true), expected);
        expect(await cache.exists(), isFalse);
        expect(await load(aspect), expected);
        for (var i = 0; i < 100 && !await cache.exists(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(await cache.length(), 320 * 1920 * 4);
        final original = await cache.readAsBytes();
        // A distinct marker proves the second decode actually used the cache.
        original[0] = 0x42;
        await LocalImages.cache(photo, original);
        expect((await load(aspect)).$3, 0x4276a1ff);
        await cache.writeAsBytes([0, 1, 2]);
        expect(await load(aspect), expected);
        await photo.delete();
        await expectLater(load(aspect), throwsA(isA<FileSystemException>()));
      },
    );
  }

  test('small photos stay small and skip the extra file', () async {
    await createPhoto(140, 88);
    expect(await load(140 / 88), (140, 88, 0x2a76a1ff));
    expect(await cache.exists(), isFalse);
  });
}
