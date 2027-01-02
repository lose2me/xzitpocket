import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import '../data/widget_png.dart';
import '../domain/widget_appearance.dart';
import 'kit.dart';
import 'wallpaper.dart';

const _height = 320.0, _width = _height * WidgetKind.wideAspect;
const _density = _width / WidgetKind.previewWidth;

// WidgetWallpaperRender scales the two box filters by 0.7 on Android.
int _blurRadius(Json style) =>
    (style.real('wallBlur', 8).clamp(0, 24) * _density * .7).round();

/// Each imported photo has an immutable, unique name. Colours, text size and
/// opacity are applied by the launcher and never affect the rendered crop.
Future<bool> canReuseWidgetImage(Directory dir, Json saved, Json draft) async {
  final image = saved.str('image');
  if (image.isEmpty || image != draft.str('image')) return false;
  Object crop(Json style) => (
    style.str('wallpaper'),
    style.real('wallScale', 1),
    style.real('wallX'),
    style.real('wallY'),
    _blurRadius(style),
  );
  return crop(saved) == crop(draft) &&
      await File('${dir.path}/$image').exists();
}

/// Render once on Apply. Even an uncompressed wide background fits in
/// 688 x 320 x 4 bytes. Every launcher size shares the same small bitmap.
Future<Uint8List> widgetBackground(
  File file,
  Json style,
  WidgetKind kind,
) async {
  final bytes = await ui.ImmutableBuffer.fromFilePath(file.path);
  final codec = await ui.instantiateImageCodecWithSize(
    bytes,
    getTargetSize: (w, h) {
      final f = math.min(1.0, 1536 / math.max(w, h));
      return ui.TargetImageSize(
        width: (w * f).round(),
        height: (h * f).round(),
      );
    },
  );
  final ui.FrameInfo frame;
  try {
    frame = await codec.getNextFrame();
  } finally {
    codec.dispose();
  }
  final image = frame.image;
  final size = Size(kind.square ? _height : _width, _height);
  final crop = WallpaperCrop.from(style);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final radius = _blurRadius(style);
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    crop.frame(size),
    Paint()..filterQuality = FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final width = size.width.round(), height = size.height.round();
  final bitmap = picture.toImageSync(width, height);
  picture.dispose();
  image.dispose();
  final ByteData? pixels;
  try {
    pixels = await bitmap.toByteData(
      format: radius < 2
          ? ui.ImageByteFormat.rawStraightRgba
          : ui.ImageByteFormat.rawRgba,
    );
  } finally {
    bitmap.dispose();
  }
  return encodeWidgetThumbnail(
    Uint8List.sublistView(pixels!),
    width,
    height,
    radius,
  );
}

/// Use the cropped thumbnail in the gallery. The editor displays the
/// original during pan, pinch and live blur adjustments.
class WidgetWallpaper extends StatelessWidget {
  const WidgetWallpaper(this.style, {required this.editing, super.key});
  final Json style;
  final bool editing;

  static ResizeImage previewOf(File file) => ResizeImage(
    FileImage(file),
    width: 1536,
    height: 1536,
    policy: ResizeImagePolicy.fit,
  );

  @override
  Widget build(BuildContext context) {
    final name = style.str(editing ? 'wallpaper' : 'image');
    final dir = context.read.files;
    if (name.isEmpty || dir == null) return const SizedBox.shrink();
    final file = File('${dir.path}/$name');
    final image = Image(
      image: previewOf(file),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    if (!editing) return image;
    final crop = WallpaperCrop.from(style);
    final radius = _blurRadius(style);
    // Match the variance of two discrete boxes while dragging. The exact
    // integer filter only runs once, when the user applies the edit.
    final blur = math.sqrt(2 * radius * (radius + 1) / 3) / _density;
    return ClipRect(
      child: ImageFiltered(
        enabled: radius >= 2,
        imageFilter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.clamp,
        ),
        child: LayoutBuilder(
          builder: (c, box) => Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fromRect(rect: crop.frame(box.biggest), child: image),
            ],
          ),
        ),
      ),
    );
  }
}
