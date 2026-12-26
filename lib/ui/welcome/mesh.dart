import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'lights.dart';

/// Bicubic patches with constant end tangents, sampled on the original
/// 37 by 49 grid. Topology and the cubic basis are shared between frames.
class WelcomeMesh {
  final lights = WelcomeLights();
  static const _steps = 12;
  static const _cols = 3 * _steps + 1, _rows = 4 * _steps + 1;
  static final _triangles = Uint16List.fromList([
    for (int y = 0; y < _rows - 1; y++)
      for (int i = y * _cols; i < (y + 1) * _cols - 1; i++) ...[
        i,
        i + 1,
        i + _cols,
        i + _cols,
        i + 1,
        i + _cols + 1,
      ],
  ]);
  static double _smooth(double t) => t * t * (3 - 2 * t);
  static final _basis = List.generate(_steps + 1, (i) => _smooth(i / _steps));
  // Control point, excursion on each axis and angular velocity.
  static const _points = <(double, double, double, double, double)>[
    (-0.09, -0.02, 0, 0, 1),
    (0.4, -0.03, 0.1, 0, 1),
    (0.72, -0.04, 0, 0, 1),
    (1.09, -0.04, 0, 0, 1),
    (-0.09, 0.26, 0, 0.09, 1),
    (0.33, 0.32, 0.15, 0.14, 0.8),
    (0.72, 0.36, 0.13, 0.13, 1),
    (1.09, 0.25, 0, 0, 1),
    (-0.09, 0.5, 0, 0.09, 1),
    (0.33, 0.66, 0.1, 0.09, -1),
    (0.71, 0.65, 0.08, 0.1, 1),
    (1.09, 0.5, 0, 0, 1),
    (-0.09, 0.8, 0, 0, 1),
    (0.29, 0.87, 0.1, 0, 1),
    (0.82, 0.85, 0, 0, 1),
    (1.09, 0.75, 0, 0, 1),
    (-0.09, 1.06, 0, 0, 1),
    (0.4, 1.06, 0, 0, 1),
    (0.72, 1.05, 0, 0, 1),
    (1.09, 1.06, 0, 0, 1),
  ];
  final _xy = Float32List(_cols * _rows * 2);
  final _rgba = Int32List(_cols * _rows);
  final _grid = List.filled(20, Offset.zero);

  // Initial glow follows two acceleration-limited springs from the source.
  // Its input is fixed, so the first two seconds can be tabulated once.
  static final _pulse = () {
    double on = 0, velocity = 0, glow = 0, speed = 0;
    return List<double>.generate(120, (_) {
      double approach(double delta, double v, double cap) =>
          v + (delta - v).clamp(-cap, cap);
      final drive = (1 - on) * .19;
      velocity = approach(drive, velocity, .018);
      on += velocity;
      velocity = math.min(velocity, drive);
      final target = (velocity * 6).clamp(0.0, 1.3);
      final change = (target - glow) * .31937504;
      speed = approach(change, speed, .027);
      glow += speed;
      speed = change >= 0 ? math.min(speed, change) : math.max(speed, change);
      return 1 + .25 * glow;
    });
  }();

  int _sample(double x, double y, double power) {
    double r = .949, g = .961, b = .984;
    for (int i = 0; i < 8; i++) {
      final light = lights.positions[i];
      final dx = light.dx - x;
      final dy = light.dy - y;
      final d = dx * dx + dy * dy;
      if (d >= .25) continue;
      final t = _smooth(1 - 2 * math.sqrt(d));
      final color = lights.colors[i];
      r += (color.r - r) * t;
      g += (color.g - g) * t;
      b += (color.b - b) * t;
    }
    final luma = .2126 * r + .7152 * g + .0722 * b;
    int channel(double value) =>
        ((luma + (value - luma) * power) * 286.875).round().clamp(0, 255);
    return 0xff000000 | (channel(r) << 16) | (channel(g) << 8) | channel(b);
  }

  void draw(
    Canvas canvas,
    Size size,
    double time,
    double progress,
    double background,
  ) {
    lights.update(time, background: background);
    for (int i = 0; i < _points.length; i++) {
      final (x, y, w, h, rate) = _points[i];
      final phase = i + rate * time * .8;
      _grid[i] = Offset(
        x + w * math.cos(phase) * progress,
        y + h * math.sin(phase) * progress,
      );
    }
    final power = time >= 2 ? 1.0 : _pulse[(time * 60).floor()];
    for (int y = 0; y < _rows; y++) {
      final row = math.min(3, y ~/ _steps);
      final v = y - row * _steps;
      final ty = _basis[v];
      final dy = (v / _steps - ty) / 4;
      for (int x = 0; x < _cols; x++) {
        final col = math.min(2, x ~/ _steps);
        final u = x - col * _steps;
        final tx = _basis[u];
        final dx = (u / _steps - tx) / 3;
        final corner = row * 4 + col;
        final a = _grid[corner], b = _grid[corner + 1];
        final c = _grid[corner + 4], d = _grid[corner + 5];
        double patch(double p, double q, double r, double s) {
          final top = p + (q - p) * tx;
          return top + (r + (s - r) * tx - top) * ty;
        }

        final index = y * _cols + x;
        _xy[2 * index] = (patch(a.dx, b.dx, c.dx, d.dx) + dx) * size.width;
        _xy[2 * index + 1] =
            (1 - patch(a.dy, b.dy, c.dy, d.dy) - dy) * size.height;
        _rgba[index] = _sample(
          x / (_cols - 1) - .5,
          .5 - y / (_rows - 1),
          power,
        );
      }
    }
    final mesh = Vertices.raw(
      VertexMode.triangles,
      _xy,
      colors: _rgba,
      indices: _triangles,
    );
    canvas.drawVertices(
      mesh,
      BlendMode.modulate,
      Paint()..color = const Color(0xffffffff),
    );
    mesh.dispose();
  }
}
