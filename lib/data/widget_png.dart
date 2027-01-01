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
  final blurred = radius >= 2;
  if (blurred) _blur(Uint32List.sublistView(rgba), width, height, radius);
  return _png(rgba, width, height, opaque: blurred);
});

/// Match nexio-native pixels::blur_in_place. Each sliding window clamps the
/// edges, truncates RGB and writes an opaque pixel. Writing the transpose
/// lets the vertical pass reuse the same contiguous reads as the horizontal.
void _blur(Uint32List pixels, int width, int height, int radius) {
  final temp = Uint32List(pixels.length);
  final count = 2 * radius + 1;
  // The largest widget radius is 34. Each sum fits in 16 bits, so red
  // and blue can share a register without carrying across channels.
  const redBlue = 0x00ff00ff;
  const green = 0x0000ff00;
  // For at most 69 samples the rounding error is <= 69*255/2^24,
  // less than the smallest non-zero step (1/69) before truncation.
  final reciprocal = ((1 << 24) + count - 1) ~/ count;
  int mean(int sum) => (sum * reciprocal) >>> 24;

  void pass(Uint32List src, Uint32List dst, int w, int h) {
    for (var y = 0; y < h; y++) {
      final start = y * w;
      final end = start + w - 1;
      var rb = (radius + 1) * (src[start] & redBlue);
      var g = (radius + 1) * (src[start] & green);
      for (var i = 1; i <= radius; i++) {
        final pixel = src[math.min(start + i, end)];
        rb += pixel & redBlue;
        g += pixel & green;
      }
      // Slide both ends of the window, holding each one at the edge.
      var leaving = start, entering = math.min(start + radius + 1, end);
      for (var x = 0; x < w; x++) {
        dst[x * h + y] =
            0xff000000 |
            (mean(rb >>> 16) << 16) |
            (mean(g >>> 8) << 8) |
            mean(rb & 0xffff);
        final left = src[leaving];
        final right = src[entering];
        if (x >= radius) leaving++;
        if (entering < end) entering++;
        rb += (right & redBlue) - (left & redBlue);
        g += (right & green) - (left & green);
      }
    }
  }

  for (var i = 0; i < 2; i++) {
    pass(pixels, temp, width, height);
    pass(temp, pixels, height, width);
  }
}

/// Blurred images are opaque. Omit the constant alpha channel only for
/// those images, keeping straight RGBA when the source can be transparent.
Uint8List _png(Uint8List rgba, int width, int height, {required bool opaque}) {
  final stride = width * 4;
  final scan = Uint8List((width * (opaque ? 3 : 4) + 1) * height);
  var dest = 0;
  for (var y = 0; y < height; y++) {
    scan[dest++] = 2; // PNG Up. The row before the first is all zeros.
    final end = (y + 1) * stride;
    for (var i = y * stride; i < end; i += 4) {
      final prev = i - stride;
      scan[dest++] = rgba[i] - (y == 0 ? 0 : rgba[prev]);
      scan[dest++] = rgba[i + 1] - (y == 0 ? 0 : rgba[prev + 1]);
      scan[dest++] = rgba[i + 2] - (y == 0 ? 0 : rgba[prev + 2]);
      if (!opaque) scan[dest++] = rgba[i + 3] - (y == 0 ? 0 : rgba[prev + 3]);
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
    ..setUint8(9, opaque ? 2 : 6);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibEncoder(level: 1).convert(scan));
  chunk('IEND', const []);
  return output.takeBytes();
}
