import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;

/// The editor supplies one 320px-high crop on Apply. Filter and encode the
/// isolate's private copy without blocking an animation or another gesture.
Future<Uint8List> encodeWidgetThumbnail(
  Uint8List rgba,
  int width,
  int height,
  int radius,
) => Isolate.run(() {
  if (radius >= 2) _blur(rgba, width, height, radius);
  return _png(rgba, width, height);
});

/// Match nexio-native pixels::blur_in_place. Each sliding window clamps the
/// edges, truncates RGB and writes an opaque pixel. Writing the transpose
/// lets the vertical pass reuse the same contiguous reads as the horizontal.
void _blur(Uint8List pixels, int width, int height, int radius) {
  final temp = Uint8List(pixels.length);
  final count = 2 * radius + 1;
  void pass(Uint8List src, Uint8List dst, int w, int h) {
    for (var y = 0; y < h; y++) {
      final start = y * w * 4;
      var r = (radius + 1) * src[start];
      var g = (radius + 1) * src[start + 1];
      var b = (radius + 1) * src[start + 2];
      for (var i = 1; i <= radius; i++) {
        final pos = start + i * 4;
        r += src[pos];
        g += src[pos + 1];
        b += src[pos + 2];
      }
      for (var x = 0; x < w; x++) {
        final pos = (x * h + y) * 4;
        dst[pos] = r ~/ count;
        dst[pos + 1] = g ~/ count;
        dst[pos + 2] = b ~/ count;
        dst[pos + 3] = 255;
        final left = start + 4 * math.max<int>(x - radius, 0);
        final right = start + 4 * math.min<int>(x + radius + 1, w - 1);
        r += src[right] - src[left];
        g += src[right + 1] - src[left + 1];
        b += src[right + 2] - src[left + 2];
      }
    }
  }

  for (var i = 0; i < 2; i++) {
    pass(pixels, temp, width, height);
    pass(temp, pixels, height, width);
  }
}

/// A single lossless RGBA8 image. Adjacent rows are similar after blur,
/// so the PNG Up filter gives fast compression without trying every filter.
Uint8List _png(Uint8List rgba, int width, int height) {
  final stride = width * 4;
  final scan = Uint8List((stride + 1) * height);
  scan.setRange(1, stride + 1, rgba);
  for (var y = 1; y < height; y++) {
    final offset = y * stride;
    final row = offset + y;
    scan[row] = 2; // Up
    for (var x = 0; x < stride; x++) {
      scan[row + x + 1] = rgba[offset + x] - rgba[offset + x - stride];
    }
  }

  final output = BytesBuilder(copy: false)
    ..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void integer(int value) =>
      output.add((ByteData(4)..setUint32(0, value)).buffer.asUint8List());
  void chunk(String type, List<int> data) {
    integer(data.length);
    output
      ..add(type.codeUnits)
      ..add(data);
    integer(getCrc32(data, getCrc32(type.codeUnits)));
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 6);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibEncoder(level: 1).convert(scan));
  chunk('IEND', const []);
  return output.takeBytes();
}
