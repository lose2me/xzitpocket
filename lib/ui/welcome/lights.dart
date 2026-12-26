import 'dart:math' as math;
import 'dart:ui';
import 'package:material_color_utilities/material_color_utilities.dart'
    show ColorUtils;

/// The Android welcome scene drives each of the eight lights with three
/// samples of gradient noise, then separates lights that have drifted together.
class WelcomeLights {
  final positions = List.filled(8, Offset.zero);
  final colors = List.filled(8, const Color(0xff998fef));

  static const _palette = [
    [0xff998fef, 0xff98aafa],
    [0xffe58ba7, 0xffd5a2e6],
    [0xffffad5b, 0xffffd2c6],
    [0xffa5dd63, 0xffece071],
    [0xff1284c6, 0xff49d0d0],
  ];
  static final _lab = [
    for (final shades in _palette)
      [for (final color in shades) ColorUtils.labFromArgb(color)],
  ];
  static final _delay = List.generate(8, (i) {
    final value = math.sin(i * 311.7 + 3.1) * 43758.5453;
    return (value - value.floor()) * .7;
  });

  // A delayed light starts its next transition from the actual interpolated
  // color, not the unvisited endpoint of the previous transition.
  final _origins = List.generate(
    8,
    (i) => List.of(_lab.first[i % 4 == 3 ? 1 : 0]),
  );
  int _cycle = 0;
  static final _paper = ColorUtils.labFromArgb(0xfff7f7f7);
  void _tint(double time, double background) {
    final phase = time / 3.75;
    final next = phase.floor();
    if (next < _cycle || next - _cycle > 40) {
      _cycle = math.max(0, next - 40);
      for (int i = 0; i < _origins.length; i++) {
        _origins[i].setAll(0, _lab.first[i % 4 == 3 ? 1 : 0]);
      }
    }
    while (_cycle < next) {
      for (int i = 0; i < 8; i++) {
        final old = _origins[i];
        final dest = _lab[_cycle % _lab.length][i % 4 == 3 ? 1 : 0];
        for (int k = 0; k < 3; k++) {
          old[k] += (dest[k] - old[k]) * (1 - _delay[i]);
        }
      }
      _cycle++;
    }
    for (int i = 0; i < 8; i++) {
      final old = _origins[i];
      final dest = _lab[_cycle % _lab.length][i % 4 == 3 ? 1 : 0];
      final t = math.max(0.0, phase - _cycle - _delay[i]);
      double channel(int k) {
        final value = old[k] + t * (dest[k] - old[k]);
        return value + (_paper[k] - value) * background;
      }

      colors[i] = Color(
        ColorUtils.argbFromLab(channel(0), channel(1), channel(2)),
      );
    }
  }

  static const _bias = <double>[
    0.014157542,
    0.059622217,
    0.43998376,
    0.17611521,
    0.090856686,
    0.12005536,
    0.0061947918,
    -0.009828722,
  ];
  static const _scale = <double>[
    0.9861065,
    0.9450211,
    0.69757277,
    0.85146916,
    0.9174249,
    0.8930299,
    0.99426275,
    0.99026734,
  ];
  static const _seed = <double>[
    -80.79679,
    -151.77667,
    289.53015,
    133.59625,
    152.01352,
    90.91115,
    -256.38846,
    78.98083,
    230.8243,
    -136.37402,
    -38.153152,
    159.89685,
    -13.360941,
    -157.33534,
    -135.0559,
    -84.44102,
    -200.09569,
    -8.089579,
    238.59375,
    245.52487,
    -263.6614,
    242.79184,
    2.7137518,
    9.775186,
  ];
  // Standard 256-entry permutation shared by the two axes.
  // dart format off
  static const _perm = [
    151, 160, 137, 91, 90, 15, 131, 13, 201, 95, 96, 53, 194, 233, 7, 225,
    140, 36, 103, 30, 69, 142, 8, 99, 37, 240, 21, 10, 23, 190, 6, 148,
    247, 120, 234, 75, 0, 26, 197, 62, 94, 252, 219, 203, 117, 35, 11, 32,
    57, 177, 33, 88, 237, 149, 56, 87, 174, 20, 125, 136, 171, 168, 68, 175,
    74, 165, 71, 134, 139, 48, 27, 166, 77, 146, 158, 231, 83, 111, 229, 122,
    60, 211, 133, 230, 220, 105, 92, 41, 55, 46, 245, 40, 244, 102, 143, 54,
    65, 25, 63, 161, 1, 216, 80, 73, 209, 76, 132, 187, 208, 89, 18, 169,
    200, 196, 135, 130, 116, 188, 159, 86, 164, 100, 109, 198, 173, 186, 3, 64,
    52, 217, 226, 250, 124, 123, 5, 202, 38, 147, 118, 126, 255, 82, 85, 212,
    207, 206, 59, 227, 47, 16, 58, 17, 182, 189, 28, 42, 223, 183, 170, 213,
    119, 248, 152, 2, 44, 154, 163, 70, 221, 153, 180, 155, 167, 43, 172, 9,
    129, 22, 39, 253, 19, 98, 108, 110, 79, 113, 224, 232, 178, 185, 112, 104,
    218, 246, 97, 228, 251, 34, 242, 193, 238, 210, 144, 12, 191, 179, 162, 241,
    81, 51, 145, 235, 249, 14, 239, 107, 49, 192, 214, 31, 181, 199, 106, 157,
    184, 84, 204, 176, 115, 121, 50, 45, 127, 4, 150, 254, 138, 236, 205, 93,
    222, 114, 67, 29, 24, 72, 243, 141, 128, 195, 78, 66, 215, 61, 156, 180,
  ];
  // dart format on

  static double _grad(int h, double x, double y) {
    final flip = (h & 4) != 0;
    return ((h & 2) == 0 ? 2 : -2) * (flip ? x : y) +
        ((h & 1) == 0 ? 1 : -1) * (flip ? y : x);
  }

  static double _angle(int index, double t) {
    // All x coordinates are half-integers so the horizontal blend is 0.5.
    final y = _seed[index] + t * .035;
    final row = y.floor();
    final f = y - row;
    final v = f * f * f * (f * (f * 6 - 15) + 10);
    double edge(int j, double dy) {
      final i = _perm[j & 255] + index - 9;
      return _grad(_perm[i & 255], -.5, dy) +
          _grad(_perm[(i + 1) & 255], .5, dy);
    }

    final a = edge(row, f);
    final b = edge(row + 1, f - 1);
    return (a + v * (b - a)) * (.507 * 2 * math.pi);
  }

  void update(double time, {double background = 0}) {
    _tint(time, background);
    for (int i = 0; i < 8; i++) {
      final a = _angle(i * 3, time);
      final b = _angle(i * 3 + 1, time);
      final c = _angle(i * 3 + 2, time);
      final x =
          math.cos(c) * math.cos(b) - math.sin(a) * math.sin(b) * math.sin(c);
      final y = -math.cos(a) * math.sin(c);
      positions[i] = Offset(
        (x - _bias[i]) * _scale[i] * .27,
        (i < 4 ? .35 + .22 * y : .1 * y - .31) * .9,
      );
    }
    for (int i = 0; i < 8; i++) {
      for (int j = i + 1; j < 8; j++) {
        final delta = positions[i] - positions[j];
        final d = delta.distance;
        if (d <= .001 || d >= .5) continue;
        final k = 1 - d * 2;
        final shift = delta * (k * k);
        positions[i] += shift;
        positions[j] -= shift;
      }
    }
  }
}
