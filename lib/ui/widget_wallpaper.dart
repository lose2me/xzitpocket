import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import '../domain/widget_appearance.dart';
import 'kit.dart';
import 'wallpaper.dart';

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
  final size = Size(kind.square ? 320 : 688, 320);
  final crop = WallpaperCrop.from(style);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final bounds = Offset.zero & size;
  final blur = style.real('wallBlur', 8) * 320 / (340 / 2.15);
  if (blur > 0) {
    canvas.saveLayer(
      bounds,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.clamp,
        ),
    );
  }
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    crop.frame(size),
    Paint()..filterQuality = FilterQuality.medium,
  );
  if (blur > 0) canvas.restore();
  final picture = recorder.endRecording();
  final bitmap = await picture.toImage(size.width.toInt(), size.height.toInt());
  picture.dispose();
  image.dispose();
  final png = await bitmap.toByteData(format: ui.ImageByteFormat.png);
  bitmap.dispose();
  return png!.buffer.asUint8List();
}

/// Use the cropped thumbnail in the gallery. The editor displays the
/// original during pan, pinch and live blur adjustments.
class WidgetWallpaper extends StatelessWidget {
  const WidgetWallpaper(this.style, {required this.editing, super.key});
  final Json style;
  final bool editing;

  @override
  Widget build(BuildContext context) {
    final name = style.str(editing ? 'wallpaper' : 'image');
    final dir = context.read.files;
    if (name.isEmpty || dir == null) return const SizedBox.shrink();
    final file = File('${dir.path}/$name');
    final image = Image(
      image: ResizeImage(
        FileImage(file),
        width: 1536,
        height: 1536,
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    if (!editing) return image;
    final crop = WallpaperCrop.from(style);
    final blur = style.real('wallBlur', 8);
    return ClipRect(
      child: ImageFiltered(
        enabled: blur > 0,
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
