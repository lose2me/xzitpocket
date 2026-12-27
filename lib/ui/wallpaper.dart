import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'chrome.dart';
import 'kit.dart';
import 'wallpaper_image.dart';

/// Only decode a thumbnail when choosing the default foreground. Both the
/// brightness sample and the photo itself stay in the app's private directory.
Future<({double aspect, double luma})> inspectWallpaper(Uint8List data) async {
  if (data.isEmpty || data.length > 24 * 1024 * 1024) {
    throw const FormatException();
  }
  final bytes = await ui.ImmutableBuffer.fromUint8List(data);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(bytes);
    final w = descriptor.width, h = descriptor.height;
    final ratio = w / h;
    if (w <= 0 || h <= 0 || ratio > 100 || ratio < .01 || w * h > 120000000) {
      throw const FormatException();
    }
    codec = await descriptor.instantiateCodec(
      targetWidth: w >= h ? math.min(96, w) : null,
      targetHeight: h > w ? math.min(96, h) : null,
    );
    image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (pixels == null) throw const FormatException();
    // Match NativePixels' 16×16 cell centres and RGB weights. rawRgba
    // is premultiplied, like the Android bitmap passed to the Rust sampler.
    final rgba = Uint8List.sublistView(pixels);
    final width = image.width, height = image.height;
    const side = 16;
    var sum = 0;
    for (var y = 0; y < side; y++) {
      final row = (2 * y + 1) * height ~/ (2 * side) * width;
      for (var x = 0; x < side; x++) {
        final column = (2 * x + 1) * width ~/ (2 * side);
        final i = (row + column) * 4;
        sum += 299 * rgba[i] + 587 * rgba[i + 1] + 114 * rgba[i + 2];
      }
    }
    return (aspect: ratio, luma: sum / (side * side * 255000));
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    bytes.dispose();
  }
}

/// Owns files created by one editing session until Apply transfers them
/// to the snapshot. Cancelling also cleans up a pending photo picker.
class WallpaperDraft {
  final _created = <String, File>{};
  bool _closed = false;

  Future<Json?> pick(AppModel model, {bool fromFiles = false}) async {
    final bytes = await model.device.pickImage(fromFiles: fromFiles);
    if (bytes == null || _closed) return null;
    final info = await inspectWallpaper(bytes);
    final name = 'wallpaper-${newId()}.img';
    await save(model.files!, name, bytes);
    return {
      'wallpaper': name,
      'wallLuma': info.luma,
      'wallAspect': info.aspect,
      'wallScale': 1.0,
      'wallX': 0.0,
      'wallY': 0.0,
    };
  }

  Future<void> save(Directory dir, String name, Uint8List bytes) async {
    final file = File('${dir.path}/$name');
    try {
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      file.delete().ignore();
      rethrow;
    }
    if (_closed) {
      await file.delete();
    } else {
      _created[name] = file;
    }
  }

  void retain(Json style) {
    _created.remove(style.str('wallpaper'));
    _created.remove(style.str('image'));
  }

  void dispose() {
    _closed = true;
    for (final file in _created.values) {
      file.delete().ignore();
    }
    _created.clear();
  }
}

/// A normalized crop survives rotation, split-screen and preview scaling.
class WallpaperCrop {
  WallpaperCrop.from(Json style)
    : scale = style.real('wallScale', 1).clamp(1.0, 5.0),
      x = style.real('wallX').clamp(-1.0, 1.0),
      y = style.real('wallY').clamp(-1.0, 1.0),
      aspect = style.real('wallAspect');

  final double scale, x, y, aspect;

  Size extent(Size area, double zoom) {
    final ratio = aspect > 0 ? aspect : area.aspectRatio;
    return Size(
      math.max(area.width, area.height * ratio) * zoom,
      math.max(area.height, area.width / ratio) * zoom,
    );
  }

  Rect frame(Size area) {
    final image = extent(area, scale);
    return Offset(
          (area.width - image.width) * (1 + x) / 2,
          (area.height - image.height) * (1 + y) / 2,
        ) &
        image;
  }

  Json transform(Size area, Offset origin, Offset focal, double pinch) {
    final next = (scale * pinch).clamp(1.0, 5.0);
    final before = frame(area);
    final size = extent(area, next);
    final point = focal - (origin - before.topLeft) * (next / scale);
    double align(double delta, double extra) =>
        extra <= .01 ? 0 : (-2 * delta / extra - 1).clamp(-1.0, 1.0);
    return {
      'wallScale': next,
      'wallX': align(point.dx, size.width - area.width),
      'wallY': align(point.dy, size.height - area.height),
    };
  }
}

class Wallpaper extends StatelessWidget {
  const Wallpaper({
    super.key,
    required this.style,
    required this.motion,
    required this.preview,
    required this.child,
  });
  final Json style;
  final Listenable motion;
  final bool preview;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final dir = context.model.files;
    final name = style.str('wallpaper');
    if (dir == null ||
        !RegExp(r'^wallpaper-[a-f0-9-]{1,80}\.img$').hasMatch(name)) {
      return child;
    }
    final blur = style.real('wallBlur').clamp(0.0, 48.0);
    final tint = ScheduleChrome(context, style).background;
    final crop = WallpaperCrop.from(style);
    final tone = style.real('brightness', 1).clamp(0.0, 1.5) - 1;
    final frost =
        style.real('blur', 12) / MediaQuery.devicePixelRatioOf(context);
    final material = context.glass;
    final progressive =
        style.flag('progressiveBlur') && material != GlassMaterial.solid;
    final top = MediaQuery.paddingOf(context).top + 142;
    final share =
        !preview &&
        style.flag('cardGlass', true) &&
        material != GlassMaterial.solid;
    // Keep the same page mounted, including on a failed decode. A dark photo
    // uses white text even while loading, so the fallback must be dark too.
    final invert = MediaQuery.invertColorsOf(context);
    Widget background(Widget picture) => ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            enabled: blur > 0,
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.clamp,
            ),
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fromRect(
                    rect: crop.frame(box.biggest),
                    child: picture,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: progressive
                ? AppProgressiveBlur(color: tint, sigma: 5.4, tintOpacity: .2)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tint.withValues(alpha: .20),
                          tint.withValues(alpha: .10),
                          tint.withValues(alpha: 0),
                        ],
                        stops: const [0, .65, 1],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
    final fallback = ColoredBox(color: tint);
    Widget scene(Widget surface, int? frame) => GlassBackdrop(
      loading: frame == null,
      enabled: share && frame == 0,
      usePyramid: material.refracts,
      motion: motion,
      blur: frost,
      revision: (
        name,
        crop.scale,
        crop.x,
        crop.y,
        crop.aspect,
        tone,
        blur,
        tint,
        progressive,
        top,
        invert,
      ),
      background: surface,
      child: child,
    );
    return Image(
      excludeFromSemantics: true,
      image: WallpaperImage.provider(
        File('${dir.path}/$name'),
        crop.aspect,
        preview: preview,
      ),
      fit: BoxFit.cover,
      color: tone == 0
          ? null
          : (tone < 0 ? Colors.black : Colors.white).withValues(
              alpha: tone.abs(),
            ),
      colorBlendMode: BlendMode.srcOver,
      errorBuilder: (_, _, _) => scene(fallback, null),
      frameBuilder: (_, picture, frame, _) =>
          scene(frame == null ? fallback : background(picture), frame),
    );
  }
}
