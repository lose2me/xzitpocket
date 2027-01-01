part of '../weather.dart';

Color _tempColor(double value) {
  const stops = [
    (-10, Color(0xff4e9be0)),
    (5, Color(0xff57b7e2)),
    (14, Color(0xff5fc6d8)),
    (22, Color(0xffe4c86b)),
    (30, Color(0xfff4845f)),
  ];
  for (var i = 1; i < stops.length; i++) {
    final (a, start) = stops[i - 1];
    final (b, end) = stops[i];
    if (value <= b) {
      return Color.lerp(start, end, ((value - a) / (b - a)).clamp(0, 1))!;
    }
  }
  return stops.last.$2;
}

class _PlotScale {
  _PlotScale(this.values, this.height, {double margin = 0})
    : min = values.reduce(math.min) - margin,
      max = values.reduce(math.max) + margin;
  _PlotScale.fixed(this.values, this.height, this.min, this.max);
  final List<double> values;
  final double min, max, height;
  double at(double value) =>
      min == max ? height / 2 : height * (max - value) / (max - min);
}

Path _connect(List<Offset> points) {
  final line = Path()..moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i], dx = (b.dx - a.dx) / 3;
    final previous = points[math.max(0, i - 2)],
        next = points[math.min(points.length - 1, i + 1)];
    // Limit the slope next to a local extreme so the curve never overshoots it.
    double tangent(double left, double right) =>
        left * right <= 0 ? 0 : (2 * left * right / (left + right)) / 3;
    line.cubicTo(
      a.dx + dx,
      a.dy + tangent(a.dy - previous.dy, b.dy - a.dy),
      b.dx - dx,
      b.dy - tangent(b.dy - a.dy, next.dy - b.dy),
      b.dx,
      b.dy,
    );
  }
  return line;
}

class _TemperatureLine extends CustomPainter {
  const _TemperatureLine(
    this.scale,
    this.step,
    this.dark,
    this.top,
    this.active,
  );
  final int active;
  final _PlotScale scale;
  final double step, top;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .06)
      ..strokeWidth = .5;
    final points = <Offset>[];
    final colors = <Color>[];
    for (var i = 0; i < scale.values.length; i++) {
      final x = step * i;
      if (i > 0) canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
      final value = scale.values[i];
      points.add(Offset(x + step / 2, top + scale.at(value)));
      colors.add(_tempColor(value));
    }
    if (points.length < 2) return;
    final path = _connect([
      Offset(0, points.first.dy),
      ...points,
      Offset(size.width, points.last.dy),
    ]);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..shader = LinearGradient(colors: colors).createShader(
        Rect.fromLTRB(points.first.dx, 0, points.last.dx, size.height),
      );
    canvas.drawPath(path, paint);
    final dot = Paint()..isAntiAlias = true;
    for (var i = 0; i < points.length; i++) {
      if (i == active) {
        canvas.drawCircle(points[i], 5.4, dot..color = const Color(0xff318dfe));
        canvas.drawCircle(points[i], 4.2, dot..color = Colors.white);
      } else {
        canvas.drawCircle(points[i], 2, dot..color = colors[i]);
      }
    }
  }

  @override
  bool shouldRepaint(_TemperatureLine old) =>
      old.scale != scale ||
      old.dark != dark ||
      old.step != step ||
      old.top != top ||
      old.active != active;
}

class _RainBars extends CustomPainter {
  const _RainBars(this.values, this.peak, this.dark, {this.minutes = false});
  final bool minutes;
  final List<double?> values;
  final double peak;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint()
      ..strokeWidth = .78
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .38);
    for (var row = 0; row < 3; row++) {
      final y = row * h / 3;
      for (double x = 0; x < w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(w, x + 4), y), paint);
      }
    }
    canvas.drawLine(Offset.zero, Offset(0, h), paint);
    canvas.drawLine(Offset(0, h), Offset(w, h), paint);
    if (minutes) {
      for (double y = 0; y < h; y += 8) {
        canvas.drawLine(Offset(w, y), Offset(w, math.min(h, y + 4)), paint);
      }
    }
    final bar = Paint()
      ..color = dark ? const Color(0xff9ab9e6) : const Color(0xff4a7fc1);
    final step = w / (minutes ? 60 : values.length);
    final width = minutes
        ? math.max(step * .62, 1.5)
        : math.min(step * .68, 32.0);
    final radius = Radius.circular(math.min(3.0, width / 2));
    for (var i = 0; i < values.length; i++) {
      final x = (i + .5) * step;
      final value = values[i];
      if (value == null) {
        if (minutes) continue;
        canvas.drawLine(Offset(x - 4, h / 2), Offset(x + 4, h / 2), paint);
        continue;
      }
      if (value == 0) continue;
      final rect = Rect.fromLTRB(
        x - width / 2,
        h - math.max(2.0, h * value / peak),
        x + width / 2,
        h,
      );
      canvas.drawRRect(
        minutes
            ? RRect.fromRectAndRadius(rect, radius)
            : RRect.fromRectAndCorners(rect, topLeft: radius, topRight: radius),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_RainBars old) =>
      old.values != values ||
      old.peak != peak ||
      old.dark != dark ||
      old.minutes != minutes;
}

class _Gauge extends CustomPainter {
  const _Gauge(this.angle, this.pressure, this.ink);
  final double? angle, pressure;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 2;
    final compass = pressure == null;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final ticks = compass ? 72 : 60;
    final fraction = ((pressure ?? 980) - 980) / 60;
    for (var i = 0; i < ticks; i++) {
      final theta =
          (compass ? -90 + 360 * i / ticks : 136 + 268 * i / (ticks - 1)) *
          math.pi /
          180;
      final major = i % 18 == 0;
      final alpha = compass && major ? .64 : .28;
      paint
        ..strokeWidth = compass ? 1.15 : 1.9
        ..color = !compass && i / (ticks - 1) <= fraction
            ? const Color(0xff2287ff)
            : ink.withValues(alpha: alpha);
      canvas.drawLine(
        center + Offset.fromDirection(theta, r),
        center +
            Offset.fromDirection(theta, r - (compass ? (major ? 7 : 3) : 5)),
        paint,
      );
    }
    if (!compass) return;
    canvas.drawCircle(
      center,
      r * .47,
      paint..color = ink.withValues(alpha: .08),
    );
    if (angle == null) return;
    final dir = (angle! - 90) * math.pi / 180;
    final head = Offset.fromDirection(dir, r * .5),
        tip = Offset.fromDirection(dir, r * .91);
    paint
      ..strokeWidth = 1.9
      ..color = ink;
    canvas.drawLine(center + head, center + tip, paint);
    canvas.drawCircle(center + tip, 3, paint);
    canvas.drawLine(center - head, center - tip * .95, paint);
    final root = center - tip * .8;
    final side = Offset.fromDirection(dir + math.pi / 2, 4);
    canvas.drawPath(
      Path()
        ..moveTo((root + side).dx, (root + side).dy)
        ..lineTo((center - tip * 1.1).dx, (center - tip * 1.1).dy)
        ..lineTo((root - side).dx, (root - side).dy)
        ..lineTo((center - tip * .88).dx, (center - tip * .88).dy)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Gauge old) =>
      old.angle != angle || old.pressure != pressure || old.ink != ink;
}

class _SunArc extends CustomPainter {
  const _SunArc(this.progress, this.ink);
  final double? progress;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = ink.withValues(alpha: .22);
    Offset point(double t) => Offset(t * w, h * (.9 - 2.88 * t * (1 - t)));
    Path arc(double t) => Path()
      ..moveTo(0, h * .9)
      ..quadraticBezierTo(
        w * t / 2,
        h * (.9 - 1.44 * t),
        point(t).dx,
        point(t).dy,
      );
    canvas.drawPath(arc(1), p);
    if (progress case final f?) {
      const warm = Color(0xffffbd55);
      canvas.drawPath(arc(f), p..color = warm);
      canvas.drawCircle(
        point(f),
        7,
        p
          ..style = PaintingStyle.fill
          ..color = warm.withValues(alpha: .28),
      );
      canvas.drawCircle(point(f), 4, p..color = warm);
    }
  }

  @override
  bool shouldRepaint(_SunArc old) => old.progress != progress || old.ink != ink;
}
