import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import '../data/local_images.dart';

/// Only the app's full-screen background uses this cache. Source files have
/// immutable, unique names. Previews and animated images use normal codecs.
class WallpaperImage extends FileImage {
  const WallpaperImage(super.file, this.aspect);
  final double aspect;
  static const limit = 1920;

  static ResizeImage previewOf(File source) => _fit(FileImage(source));

  static ResizeImage provider(
    File source,
    double aspect, {
    bool preview = false,
  }) => preview || aspect <= 0
      ? previewOf(source)
      : _fit(WallpaperImage(source, aspect));

  static ResizeImage _fit(FileImage source) => ResizeImage(
    source,
    width: limit,
    height: limit,
    policy: ResizeImagePolicy.fit,
  );

  @override
  ImageStreamCompleter loadImage(FileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _open(decode), scale: scale);

  Future<ui.Codec> _open(ImageDecoderCallback decode) async {
    final cache = LocalImages.pixels(file);
    Future<ui.Codec> openPhoto() async =>
        decode(await ui.ImmutableBuffer.fromFilePath(file.path));
    final width = aspect < 1 ? (limit * aspect).floor() : limit;
    final height = aspect < 1 ? limit : limit ~/ aspect;
    final bytes = width * height * 4;
    final (source, pixels) = await (file.stat(), cache.stat()).wait;
    if (source.type != FileSystemEntityType.file || source.size == 0) {
      throw const FileSystemException('Missing wallpaper');
    }
    if (pixels.type == FileSystemEntityType.file &&
        pixels.size == bytes &&
        !pixels.modified.isBefore(source.modified)) {
      return _Still(() async {
        try {
          return await _read(cache, width, height);
        } on Exception {
          // The OS may reclaim a cache file between stat and open.
          final codec = await openPhoto();
          try {
            return await codec.getNextFrame();
          } finally {
            codec.dispose();
          }
        }
      });
    }
    final original = await openPhoto();
    if (original.frameCount != 1) return original;
    return _Still(() async {
      final frame = await original.getNextFrame();
      final image = frame.image;
      if (image.width == width && image.height == height) {
        _save(image.clone()).ignore();
      }
      return frame;
    }, release: original.dispose);
  }

  Future<ui.FrameInfo> _read(File cache, int width, int height) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(cache.path);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      if (buffer.length != width * height * 4) throw const FormatException();
      descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: width,
        height: height,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      codec = await descriptor.instantiateCodec();
      return await codec.getNextFrame();
    } finally {
      // Impeller can read the mapped data on another thread until the frame is complete.
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  Future<void> _save(ui.Image image) async {
    final data = await image.toByteData().whenComplete(image.dispose);
    if (data != null) await LocalImages.cache(file, data.buffer.asUint8List());
  }
}

/// The stream owns the source codec until its first frame is delivered.
class _Still implements ui.Codec {
  _Still(this.read, {this.release});
  final Future<ui.FrameInfo> Function() read;
  final void Function()? release;
  @override
  int get frameCount => 1;
  @override
  int get repetitionCount => 0;
  @override
  Future<ui.FrameInfo> getNextFrame() => read();
  @override
  void dispose() => release?.call();
}
