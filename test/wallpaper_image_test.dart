import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/local_images.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/wallpaper.dart';
import 'package:xzitpocket/ui/wallpaper_image.dart';
import 'package:xzitpocket/ui/widget_wallpaper.dart';
import 'support.dart';

class _PhotoPicker extends Device {
  _PhotoPicker(this.source);
  final File source;

  @override
  Future<Uint8List?> pickImage({bool fromFiles = false}) =>
      source.readAsBytes();
}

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

  for (final widget in [false, true]) {
    test(
      'changing photos releases only the discarded preview (widget=$widget)',
      () async {
        await createPhoto(280, 140);
        final model = fixture(device: _PhotoPicker(photo))
          ..files = photo.parent;
        addTearDown(model.dispose);
        final preview = widget
            ? WidgetWallpaper.previewOf
            : WallpaperImage.previewOf;
        final draft = widget
            ? WallpaperDraft(previewOf: preview)
            : WallpaperDraft();

        Future<ResizeImageKey> view(Json style) async {
          final file = File('${photo.parent.path}/${style.str('wallpaper')}');
          final image = preview(file);
          final key = await image.obtainKey(ImageConfiguration.empty);
          final stream = image.resolve(ImageConfiguration.empty);
          final ready = Completer<ImageInfo>();
          final listener = ImageStreamListener(
            (info, _) => ready.complete(info),
            onError: ready.completeError,
          );
          stream.addListener(listener);
          (await ready.future).dispose();
          stream.removeListener(listener);
          expect(imageCache.containsKey(key), isTrue);
          return key;
        }

        final first = await view((await draft.pick(model))!);
        final next = (await draft.pick(model))!;
        final second = await view(next);
        expect(imageCache.containsKey(first), isFalse);
        // A failed replacement leaves the visible draft intact. Clearing it
        // should release its cache entry while the editor stays open.
        final original = await photo.readAsBytes();
        await photo.writeAsBytes([]);
        await expectLater(draft.pick(model), throwsFormatException);
        expect(imageCache.containsKey(second), isTrue);
        draft.discardPreview();
        await photo.writeAsBytes(original);
        expect(imageCache.containsKey(second), isFalse);

        final finalStyle = (await draft.pick(model))!;
        final retained = await view(finalStyle);
        final saved = File(
          '${photo.parent.path}/${finalStyle.str('wallpaper')}',
        );
        draft.retain(finalStyle);
        draft.dispose();
        expect(await saved.readAsBytes(), original);
        expect(imageCache.containsKey(retained), isFalse);
      },
    );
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
