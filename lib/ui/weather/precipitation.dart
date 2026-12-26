part of '../weather.dart';

class _Ice extends StatefulWidget {
  const _Ice(this.kind, this.seconds);
  final _WeatherKind kind;
  final ValueNotifier<double> seconds;

  @override
  State<_Ice> createState() => _IceState();
}

class _IceState extends State<_Ice> {
  static final program = ui.FragmentProgram.fromAsset(
    'assets/shaders/weather_ice.frag',
  );
  ui.FragmentShader? shader;

  @override
  void initState() {
    super.initState();
    program.then((p) {
      if (mounted) setState(() => shader = p.fragmentShader());
    });
  }

  @override
  void dispose() {
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: const ValueKey('weather-ice'),
    painter: shader == null
        ? null
        : _IceMask(shader!, widget.seconds, widget.kind == _WeatherKind.frost),
    willChange: shader != null,
  );
}

class _IceMask extends CustomPainter {
  _IceMask(this.shader, this.seconds, this.frost) : super(repaint: seconds);
  final ui.FragmentShader shader;
  final ValueNotifier<double> seconds;
  final bool frost;
  @override
  void paint(Canvas canvas, Size size) {
    final t = seconds.value;
    final progress = frost
        ? .625 + .275 * math.sin(t * .12)
        : .30 + .15 * math.sin(t * .05);
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, t)
      ..setFloat(3, frost ? 1 : 0)
      ..setFloat(4, progress)
      ..setFloat(5, math.min(1, t / 1.5));
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_IceMask old) =>
      shader != old.shader || frost != old.frost || seconds != old.seconds;
}

class _Rain extends CustomPainter {
  _Rain(this.sky, this.seconds, this.opacity) : super(repaint: seconds);
  final _Sky sky;
  final ValueNotifier<double> seconds;
  final double opacity;
  static final _streaks = _seed();
  static List<List<double>> _seed() {
    final random = math.Random(41);
    return List.generate(
      144,
      (_) => List.generate(6, (_) => random.nextDouble()),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = seconds.value;
    final level = sky.rain;
    final count = (24 + 120 * level).floor();
    final color = sky.night ? const Color(0xff8fa9c4) : const Color(0xffa8c4de);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i < count; i++) {
      final seed = _streaks[i];
      final speed = .45 + .8 * level + seed[0] * .5;
      final x = seed[1] * size.width;
      final y = ((seed[2] + t * speed) % 1.1 - .05) * size.height;
      final length = (.022 + seed[3] * .032) * size.height;
      final alpha =
          (sky.night ? .16 + seed[4] * .14 : .24 + seed[4] * .16) *
          (.6 + .5 * level) *
          opacity;
      paint.strokeWidth = 1.6 + seed[5] * 1.2;
      final middle = Offset(x, y + length * .55);
      canvas.drawLine(
        Offset(x, y),
        middle,
        paint..color = color.withValues(alpha: alpha * .22),
      );
      canvas.drawLine(
        middle,
        Offset(x, y + length),
        paint..color = color.withValues(alpha: alpha * .68),
      );
    }
    if (sky.kind == _WeatherKind.thunder) {
      final k = t % 9;
      if (k > 1.7) return;
      final strength = .45 + _streaks[(t ~/ 9) % _streaks.length][0] * .55;
      final pulse =
          math.exp(-k * 4.2) + (k > .22 ? math.exp(-(k - .22) * 7) * .55 : 0);
      final flash = pulse * strength * .22 * opacity;
      canvas.drawRect(
        Offset.zero & size,
        paint..color = const Color(0xffdbd6ff).withValues(alpha: flash),
      );
    }
  }

  @override
  bool shouldRepaint(_Rain old) =>
      sky != old.sky || seconds != old.seconds || opacity != old.opacity;
}

/// Refraction is limited to the upper cards and removed once they scroll
/// away. Keep the horizontal forecast in the tree while the effect loads.
class _Drops extends StatefulWidget {
  const _Drops(this.rain, this.seconds, this.opacity, this.child);
  final double rain;
  final ValueNotifier<double> seconds, opacity;
  final Widget child;

  @override
  State<_Drops> createState() => _DropsState();
}

class _DropsState extends State<_Drops> {
  static final program = ui.FragmentProgram.fromAsset(
    ui.ImageFilter.isShaderFilterSupported
        ? 'assets/shaders/weather_drops.frag'
        : 'assets/shaders/weather_beads.frag',
  );
  ui.FragmentShader? lens;
  @override
  void initState() {
    super.initState();
    program.then((p) {
      if (mounted) setState(() => lens = p.fragmentShader());
    });
  }

  @override
  void dispose() {
    lens?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fx = lens;
    return ValueListenableBuilder(
      valueListenable: widget.opacity,
      child: RepaintBoundary(child: widget.child),
      builder: (c, opacity, card) {
        final enabled = fx != null && opacity > 0;
        if (!ui.ImageFilter.isShaderFilterSupported) {
          return Stack(
            children: [
              card!,
              if (enabled)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(20),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _Beads(
                            fx,
                            widget.seconds,
                            widget.rain,
                            opacity,
                          ),
                          willChange: true,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }
        return ListenableBuilder(
          listenable: enabled ? widget.seconds : kAlwaysDismissedAnimation,
          child: card,
          builder: (c, child) {
            if (enabled) {
              fx
                ..setFloat(2, widget.seconds.value)
                ..setFloat(3, widget.rain)
                ..setFloat(4, opacity);
            }
            return ImageFiltered(
              enabled: enabled,
              imageFilter: enabled
                  ? ui.ImageFilter.shader(fx)
                  : ui.ImageFilter.blur(),
              child: child,
            );
          },
        );
      },
    );
  }
}

class _Beads extends CustomPainter {
  _Beads(this.shader, this.seconds, this.level, this.fade)
    : super(repaint: seconds);
  final ui.FragmentShader shader;
  final ValueNotifier<double> seconds;
  final double level, fade;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, seconds.value)
      ..setFloat(3, level)
      ..setFloat(4, fade);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_Beads old) =>
      old.shader != shader ||
      old.seconds != seconds ||
      old.level != level ||
      old.fade != fade;
}
