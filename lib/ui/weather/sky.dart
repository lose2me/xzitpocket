part of '../weather.dart';

DateTime _localTime(BuildContext c, Json p) =>
    ForecastWindow.localTime(p, c.read.clock());

// NexioSchedule WeatherFlow presets. Keep the lighting separate from the
// generic NexioUI field so a change of city doesn't create another clock.
enum _WeatherKind {
  clear(
    [
      Color(0xff8fc8e8),
      Color(0xffc6e6f7),
      Color(0xffa5d6f0),
      Color(0xfff7dcb0),
      Color(0xff7fb6de),
      Color(0xffd9eefa),
    ],
    NexioFlowMotion(
      points: [
        (0.15, 0.10, 0.95),
        (0.85, 0.25, 0.80),
        (0.28, 0.90, 1.00),
        (0.95, 0.85, 0.85),
      ],
      period: 15,
      light: 0.1,
      desaturate: 0.18,
      drift: 0.22,
      speed: 0.28,
    ),
  ),
  cloudy([
    Color(0xff8fb4cf),
    Color(0xffbacdda),
    Color(0xffa9becc),
    Color(0xffd9e4ec),
    Color(0xff9aafc0),
    Color(0xffc9d8e4),
  ], NexioFlowMotion()),
  rain(
    [
      Color(0xff4f7fa6),
      Color(0xff6d93b4),
      Color(0xff3e6d8e),
      Color(0xff8fb0c6),
      Color(0xff5e87a8),
      Color(0xff7fa3bd),
    ],
    NexioFlowMotion(
      points: [
        (0.50, -0.10, 0.90),
        (0.18, 0.52, 0.62),
        (0.84, 0.58, 0.62),
        (0.52, 1.10, 0.92),
      ],
      period: 13,
      light: 0.02,
      desaturate: 0.26,
      drift: 0.12,
      speed: 0.34,
    ),
  ),
  snow(
    [
      Color(0xffa9cbe6),
      Color(0xffd6e8f5),
      Color(0xffc4d9e8),
      Color(0xffeaf4fa),
      Color(0xffb7d3e8),
      Color(0xffddebf6),
    ],
    NexioFlowMotion(
      points: [
        (0.18, 0.18, 0.55),
        (0.74, 0.30, 0.50),
        (0.36, 0.76, 0.55),
        (0.86, 0.82, 0.50),
      ],
      period: 20,
      light: 0.08,
      desaturate: 0.16,
      drift: 0.3,
      speed: 0.2,
    ),
  ),
  frost(
    [
      Color(0xffbfd9ec),
      Color(0xffe4f1fa),
      Color(0xff9fc4de),
      Color(0xfff2faff),
      Color(0xffb2d2e8),
      Color(0xffd8eaf6),
    ],
    NexioFlowMotion(
      points: [
        (0.22, 0.24, 0.62),
        (0.70, 0.34, 0.46),
        (0.40, 0.72, 0.60),
        (0.84, 0.88, 0.56),
      ],
      period: 24,
      light: 0.04,
      desaturate: 0.1,
      drift: 0.26,
      speed: 0.16,
    ),
  ),
  thunder(
    [
      Color(0xff6e6fa4),
      Color(0xff9a93c4),
      Color(0xff4b4e86),
      Color(0xffb9a9d6),
      Color(0xff7d74b0),
      Color(0xffa79bcb),
    ],
    NexioFlowMotion(
      points: [
        (0.20, 0.12, 1.00),
        (0.76, 0.34, 0.70),
        (0.60, 0.90, 0.85),
        (0.94, 0.68, 0.60),
      ],
      period: 11,
      light: 0,
      desaturate: 0.3,
      drift: 0.36,
      speed: 0.32,
    ),
  ),
  fog(
    [
      Color(0xffa39a8b),
      Color(0xffc8c0b3),
      Color(0xff8e8778),
      Color(0xffddd7cb),
      Color(0xffb2a99b),
      Color(0xffd2cabe),
    ],
    NexioFlowMotion(
      points: [
        (0.50, 0.42, 1.60),
        (0.18, 0.78, 1.20),
        (0.86, 0.18, 1.20),
        (0.52, 0.62, 1.40),
      ],
      period: 22,
      light: 0.05,
      desaturate: 0.3,
      drift: 0.08,
      speed: 0.14,
    ),
  );

  const _WeatherKind(this.palette, this.motion);
  final List<Color> palette;
  final NexioFlowMotion motion;

  static _WeatherKind forCode(int code) => switch (code) {
    0 => clear,
    45 || 48 => fog,
    56 || 57 || 66 || 67 => frost,
    71 || 73 || 75 || 77 || 85 || 86 => snow,
    51 || 53 || 55 || 61 || 63 || 65 || 80 || 81 || 82 => rain,
    >= 95 => thunder,
    _ => cloudy,
  };
}

class _Sky {
  _Sky(ForecastWindow view, this.night)
    : code = view.report.integer('code'),
      amount = view.report.real('rain') {
    final today = view.today;
    final rise = parseHm(today?.str('sunrise'));
    final set = parseHm(today?.str('sunset'));
    dayness = night ? 0 : 1;
    if (rise == null || set == null || rise == set) return;
    final minute = view.local.hour * 60 + view.local.minute;
    // Distance to the nearest sunrise/sunset, including windows across midnight.
    int distance(int time) => (minute - time + 720) % 1440 - 720;
    final morning = distance(rise), evening = distance(set);
    dawn = morning.abs() < evening.abs();
    final d = dawn ? morning : -evening;
    if (d.abs() < 15) {
      glow = 1 - d * d / 225;
      dayness = .5 + d / 30;
    }
  }
  final int code;
  final bool night;
  final double amount;
  late final kind = _WeatherKind.forCode(code);
  bool dawn = false;
  double glow = 0, dayness = 1;

  bool get icy => kind == _WeatherKind.frost || kind == _WeatherKind.snow;
  bool get wet => kind == _WeatherKind.rain || kind == _WeatherKind.thunder;
  double get rain => math.max((amount / 12).clamp(0.0, 1.0), switch (code) {
    65 || 82 => .85,
    63 || 81 => .62,
    >= 95 => .8,
    _ => .22,
  });

  Color _tint(Color c) {
    final dark = Color.lerp(
      Color.lerp(c, const Color(0xff22305a), .78),
      const Color(0xff46579a),
      .15,
    );
    final light = Color.lerp(c, const Color(0xff7fa8e8), .24);
    final base = Color.lerp(dark, light, dayness);
    final warm = dawn ? const Color(0xffff8a2e) : const Color(0xffff5e24);
    return Color.lerp(
      base,
      warm,
      glow * .48,
    )!.withValues(alpha: (.74 - .2 * dayness + .10 * glow).clamp(.54, .8));
  }

  Gradient get hero {
    final (first, last) = switch (kind) {
      _WeatherKind.clear => (const Color(0xfff0b45f), const Color(0xff82c3ea)),
      _WeatherKind.rain => (const Color(0xff5c86a8), const Color(0xff87a6be)),
      _WeatherKind.cloudy when code == 3 => (
        const Color(0xff87929e),
        const Color(0xffacb5be),
      ),
      _ => (kind.palette.first, kind.palette[1]),
    };
    final top = Color.lerp(const Color(0xff2b3963), first, dayness);
    final bottom = Color.lerp(const Color(0xff48527f), last, dayness);
    final a = Color.lerp(
      top,
      dawn ? const Color(0xffffa25e) : const Color(0xfff57a5c),
      glow * .58,
    )!;
    final b = Color.lerp(
      bottom,
      dawn ? const Color(0xffffd2a0) : const Color(0xffffa882),
      glow * .46,
    )!;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0, .55, 1],
      colors: [
        (night ? a : Color.lerp(a, Colors.white, .40)!).withValues(
          alpha: night ? .34 : .62,
        ),
        (night ? b : Color.lerp(b, Colors.white, .46)!).withValues(
          alpha: night ? .14 : .30,
        ),
        b.withValues(alpha: 0),
      ],
    );
  }

  Widget background(ValueNotifier<double> seconds) => Stack(
    fit: StackFit.expand,
    children: [
      NexioFlowBackground(
        seconds: seconds,
        motion: kind.motion,
        speed: night ? .82 : 1,
        base: night ? Colors.black : const Color(0xfff4f4f4),
        colors: kind.palette.map(_tint).toList(),
      ),
      if (kind == _WeatherKind.clear)
        RepaintBoundary(child: CustomPaint(painter: _SunGlow(this, seconds))),
    ],
  );
}

class _SunGlow extends CustomPainter {
  _SunGlow(this.sky, this.seconds) : super(repaint: seconds);
  final _Sky sky;
  final ValueNotifier<double> seconds;

  @override
  void paint(Canvas canvas, Size size) {
    final low = sky.glow > 0;
    final dx = low && sky.dawn ? .18 + .66 * sky.dayness : .84;
    final dy = low ? .80 - .66 * sky.dayness : .14;
    final center = Offset(size.width * dx, size.height * dy);
    final (color, peak) = low
        ? sky.dawn
              ? (const Color(0xffffb877), .36)
              : (const Color(0xfff58a66), .34)
        : sky.night
        ? (const Color(0xffcbd8f5), .18)
        : (const Color(0xfffff1d2), .36);
    final alpha = low ? peak * (.78 + .22 * sky.glow) : peak;
    final radius = size.width * .42 * (1 + .06 * math.sin(seconds.value * .18));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(center, radius, [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * .42),
          color.withValues(alpha: 0),
        ]),
    );
  }

  @override
  bool shouldRepaint(_SunGlow old) => old.sky != sky || old.seconds != seconds;
}
