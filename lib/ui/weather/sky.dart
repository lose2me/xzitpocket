part of '../weather.dart';

DateTime _localTime(BuildContext c, Json p) =>
    ForecastWindow.localTime(p, c.read.clock());

class _WeatherSky extends StatefulWidget {
  const _WeatherSky(this.data, this.today);
  final Json data;
  final Json? today;

  @override
  State<_WeatherSky> createState() => _WeatherSkyState();
}

class _WeatherSkyState extends State<_WeatherSky>
    with SingleTickerProviderStateMixin {
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 32),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !MediaQuery.disableAnimationsOf(context) &&
        context.glass != GlassMaterial.solid;
    if (active && !_flow.isAnimating) _flow.repeat();
    if (!active && _flow.isAnimating) _flow.stop();
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.data;
    final now = _localTime(context, p);
    final day = widget.today;
    final minutes = now.hour * 60 + now.minute;
    final sunrise = parseHm(day?.str('sunrise') ?? '');
    final sunset = parseHm(day?.str('sunset') ?? '');
    double glow(int? minute) => minute == null
        ? 0
        : (1 - (minute - minutes).abs() / 55).clamp(0, 1).toDouble();
    final code = p.integer('code');
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SkyPainter(
          _flow,
          code,
          context.dark,
          glow(sunrise) - glow(sunset),
          p.real('rain'),
        ),
        isComplex: true,
      ),
    );
  }
}

/// Keep the moving sky in one isolated layer. A sheet freezes the sky at
/// its existing phase and closing it resumes from that same frame.
class _SkyPainter extends CustomPainter {
  _SkyPainter(this.flow, this.code, this.night, this.glow, this.rain)
    : super(repaint: flow);
  final Animation<double> flow;
  final int code;
  final bool night;
  final double glow, rain;

  @override
  void paint(Canvas canvas, Size size) {
    final t = flow.value * math.pi * 2;
    final colors = switch (code) {
      0 || 1 => const [
        Color(0xff8fc8e8),
        Color(0xffc6e6f7),
        Color(0xffa5d6f0),
        Color(0xfff7dcb0),
      ],
      2 || 3 => const [
        Color(0xff8fb4cf),
        Color(0xffbacdda),
        Color(0xffa9becc),
        Color(0xffd9e4ec),
      ],
      45 || 48 => const [
        Color(0xffa39a8b),
        Color(0xffc8c0b3),
        Color(0xff8e8778),
        Color(0xffddd7cb),
      ],
      71 || 73 || 75 || 77 || 85 || 86 => const [
        Color(0xffa9cbe6),
        Color(0xffd6e8f5),
        Color(0xffc4d9e8),
        Color(0xffeaf4fa),
      ],
      >= 95 => const [
        Color(0xff6e6fa4),
        Color(0xff9a93c4),
        Color(0xff4b4e86),
        Color(0xffb9a9d6),
      ],
      _ => const [
        Color(0xff4f7fa6),
        Color(0xff6d93b4),
        Color(0xff3e6d8e),
        Color(0xff8fb0c6),
      ],
    };
    Color phase(Color color) => night
        ? Color.lerp(
            Color.lerp(color, const Color(0xff252f45), .78),
            const Color(0xff4e5a83),
            .15,
          )!
        : Color.lerp(color, const Color(0xff7fa8e8), .24)!;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(
              phase(colors[2]),
              night ? const Color(0xff181c24) : Colors.white,
              night ? .62 : .27,
            )!,
            phase(colors[0]),
            Color.lerp(
              phase(colors.first),
              night ? const Color(0xff141823) : Colors.white,
              night ? .81 : .42,
            )!,
          ],
        ).createShader(rect),
    );
    void light(Color color, Alignment center, double radius, double alpha) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: center,
            radius: radius,
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    light(
      phase(colors[3]),
      Alignment(.4 * math.cos(t), -.4 + .24 * math.sin(t)),
      1.4,
      night ? .58 : .63,
    );
    light(
      phase(colors[2]),
      Alignment(.65 * math.sin(t), .47 + .25 * math.cos(t)),
      .82,
      .52,
    );
    if (glow.abs() > .01) {
      light(
        glow > 0 ? const Color(0xffff8a2e) : const Color(0xffff5e24),
        const Alignment(.42, -.77),
        1.16,
        .48 * glow.abs(),
      );
    } else if (!night && code <= 1) {
      light(
        const Color(0xfffcedc4),
        Alignment(.65 + .08 * math.cos(t), -.7),
        .73,
        .65,
      );
    }
    if (rain <= 0) return;
    final snow = code >= 71 && code <= 77 || code == 85 || code == 86;
    final count = (size.width * size.height / 5500 * (rain + .45).clamp(.6, 2))
        .round()
        .clamp(18, 180);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final speed = snow ? 3 + i % 3 : 26 + i % 12;
      final y = (flow.value * speed + i * .618034) % 1;
      final x =
          (i * .359789 + (snow ? math.sin(t * 4 + i) * .03 : -.16 * y)) % 1;
      final center = Offset(x * size.width, y * (size.height + 36) - 18);
      paint.color = Colors.white.withValues(
        alpha: (snow ? .36 : .13) + i % 7 * .013,
      );
      if (snow) {
        canvas.drawCircle(center, .8 + i % 4 * .5, paint);
      } else {
        paint.strokeWidth = .7 + i % 3 * .23;
        final length = 9.0 + i % 9;
        canvas.drawLine(
          center,
          center + Offset(-length * .16 * size.aspectRatio, length),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.code != code ||
      old.night != night ||
      old.flow != flow ||
      old.glow != glow ||
      old.rain != rain;
}
