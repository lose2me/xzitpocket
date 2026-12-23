import 'dart:math' as math;
import 'package:flutter/services.dart';
import '../domain/day.dart';
import 'kit.dart';

/// The final-class effect is local to the assistant card. Nothing ticks
/// between celebrations and painting never blocks interaction with the card.
class ClassEndCelebration extends StatefulWidget {
  const ClassEndCelebration({
    super.key,
    required this.plan,
    required this.preview,
    required this.child,
  });
  final DayPlan plan;
  final bool preview;
  final Widget child;
  @override
  State<ClassEndCelebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<ClassEndCelebration>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final driver =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 3800),
        )
        ..addListener(pulse)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => display = null);
          }
        });
  _Display? display;
  bool enabled = false;
  bool paused = false;
  DateTime? resumedAt;
  int nextPulse = 0;
  bool started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    enabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (!enabled) stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    // A paused binding can defer the final update until the first frame after resume.
    if (!paused) resumedAt = context.read.clock();
    if (paused && display != null) setState(stop);
  }

  bool get visible {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).overlaps(
      Offset.zero & MediaQuery.sizeOf(context),
    );
  }

  @override
  void didUpdateWidget(ClassEndCelebration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!enabled ||
        paused ||
        widget.preview ||
        oldWidget.preview ||
        oldWidget.plan.date != widget.plan.date ||
        oldWidget.plan.schedule != widget.plan.schedule) {
      stop();
      return;
    }
    if (!widget.plan.lastClassJustEnded(oldWidget.plan) || !visible) return;
    final resumed = resumedAt;
    if (resumed != null &&
        !oldWidget.plan.assistant.last.end.isAfter(resumed)) {
      return;
    }
    display = _Display();
    nextPulse = 0;
    started = true;
    driver.forward(from: 0);
  }

  void stop() {
    if (display == null) return;
    driver.stop();
    display = null;
  }

  void pulse() {
    final show = display;
    if (show == null || nextPulse >= show.pulses.length) return;
    final now = driver.value * 3.8;
    if (now < show.pulses[nextPulse]) return;
    final fired = show.pulses[nextPulse];
    while (nextPulse < show.pulses.length && show.pulses[nextPulse] <= now) {
      nextPulse++;
    }
    // Do not replay missed vibrations when a frame is late or the user scrolls.
    if (now - fired < .1 &&
        enabled &&
        !paused &&
        context.read.prefs.flag('haptic', true) &&
        visible) {
      HapticFeedback.lightImpact();
    }
  }

  @override
  void dispose() {
    if (started) driver.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      widget.child,
      if (display case final show?)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('class-end-fireworks'),
                painter: _Fireworks(driver, show),
                isComplex: true,
                willChange: true,
              ),
            ),
          ),
        ),
    ],
  );
}

const _colors = [
  [0xffff5252, 0xffff8a80, 0xffffcdd2, 0xffffeb3b],
  [0xffffd54f, 0xffffb300, 0xfffff176, 0xffffab40],
  [0xff40c4ff, 0xff82b1ff, 0xffb388ff, 0xffe0f7fa],
  [0xff69f0ae, 0xffb9f6ca, 0xff00e676, 0xffa7ffeb],
  [0xffff80ab, 0xffea80fc, 0xffb388ff, 0xfffff59d],
];

/// The Android renderer steps a particle every 16 ms. Solve the same
/// drag and gravity in continuous time so 60 and 120 Hz displays agree.
class _Spark {
  _Spark(
    this.birth,
    this.duration,
    this.origin,
    this.velocity,
    int color,
    this.radius, {
    this.drag = 2.03,
    this.gravity = .55,
    this.twinkle,
    this.flash = false,
  }) : color = Color(color);
  final double birth, duration, radius, drag, gravity;
  final Offset origin, velocity;
  final Color color;
  final double? twinkle;
  final bool flash;

  Offset at(double t) {
    final k = (1 - math.exp(-drag * t)) / drag;
    return origin + velocity * k + Offset(0, gravity * (t - k) / drag);
  }
}

class _Display {
  final random = math.Random();
  final sparks = <_Spark>[];
  final pulses = <double>[];
  final launches =
      <({Offset from, Offset to, double start, double flight, double curve})>[];

  _Display() {
    double at = 0;
    for (var i = 0; i < 3; i++) {
      final target = Offset(
        .1 + random.nextDouble() * .8,
        .13 + random.nextDouble() * .21,
      );
      final flight = .30 - .02 * i + random.nextDouble() * (.16 + .02 * i);
      launches.add((
        from: Offset(.1 + random.nextDouble() * .8, 1.06),
        to: target,
        start: at,
        flight: flight,
        curve: random.nextDouble() * .32 - .16,
      ));
      at += flight;
      burst(target, at, _colors[i * 2], satellites: i == 1 ? 4 : 5);
      at += i == 0 ? .20 : .16;
    }
    pulses.sort();
    sparks.sort((a, b) => a.birth.compareTo(b.birth));
  }

  void burst(
    Offset center,
    double at,
    List<int> palette, {
    int satellites = 0,
  }) {
    final mini = satellites == 0;
    pulses.add(at);
    sparks.add(
      _Spark(
        at,
        mini ? .12 : .18,
        center,
        Offset.zero,
        0xffffffff,
        mini ? 11 : 22,
        flash: true,
      ),
    );
    final count = mini ? 18 : 48;
    final angle = random.nextDouble() * 2 * math.pi;
    double any() => random.nextDouble();
    int pick() => palette[random.nextInt(palette.length)];
    for (int i = 0; i < count; i++) {
      final a =
          angle + 2 * math.pi * i / count + (any() - .5) * (mini ? .2 : .08);
      final speed = mini ? .30 + .18 * any() : .62 + .22 * any();
      sparks.add(
        _Spark(
          at,
          mini ? .45 + .25 * any() : .95 + .35 * any(),
          center,
          Offset.fromDirection(a, speed),
          palette[i % palette.length],
          (mini ? 1.8 : 2.8) + any() * 1.4,
        ),
      );
    }
    if (!mini) {
      for (int i = 0; i < 16; i++) {
        sparks.add(
          _Spark(
            at,
            .55 + any() * .30,
            center,
            Offset.fromDirection(2 * math.pi * any(), .18 + any() * .28),
            pick(),
            1.6 + any() * 1.2,
          ),
        );
      }
    }
    for (int i = 0; i < (mini ? 6 : 12); i++) {
      sparks.add(
        _Spark(
          at,
          mini ? .55 + any() * .3 : 1 + any() * .45,
          center,
          Offset.fromDirection(
            2 * math.pi * any(),
            mini ? .2 + any() * .35 : .35 + any() * .55,
          ),
          random.nextBool() ? 0xffffffff : pick(),
          1.2,
          drag: 1.58,
          twinkle: any() * 2 * math.pi,
        ),
      );
    }
    for (int i = 0; i < satellites; i++) {
      final direction = angle + 2 * math.pi * i / satellites + .5 * any() - .25;
      final shell = _Spark(
        at,
        .28 + i * .075 + any() * .05,
        center,
        Offset.fromDirection(direction, .55 + any() * .35) -
            const Offset(0, .06),
        pick(),
        4.2 + any() * 1.6,
        drag: .755,
        gravity: .32,
      );
      sparks.add(shell);
      burst(
        shell.at(shell.duration),
        at + shell.duration,
        _colors[random.nextInt(_colors.length)],
      );
    }
  }
}

class _Fireworks extends CustomPainter {
  _Fireworks(this.time, this.display) : super(repaint: time);
  final Animation<double> time;
  final _Display display;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // The status card contracts as the last countdown disappears. Scale the
    // bursts against the remaining width so a short card still shows the rings.
    final unit = math.min(
      size.width,
      math.max(size.shortestSide, math.min(172.0, size.width * .52)),
    );
    final now = time.value * 3.8;
    final origin = Offset((size.width - unit) / 2, (size.height - unit) * .18);
    final brush = Paint()..strokeCap = StrokeCap.round;
    for (final shell in display.launches) {
      final t = (now - shell.start) / shell.flight;
      if (t < 0 || t > 1) continue;
      Offset point(double v) =>
          origin +
          (Offset.lerp(shell.from, shell.to, v)! +
                  Offset(
                    shell.curve * math.sin(v * math.pi),
                    -.09 * v * (1 - v),
                  )) *
              unit;
      for (int i = 0; i < 7; i++) {
        final v = t - .018 * i;
        if (v < 0) break;
        brush.color = const Color(0xffffcd50).withValues(alpha: 1 - i / 7);
        canvas.drawCircle(point(v), unit * (.015 - .0016 * i), brush);
      }
    }
    for (final s in display.sparks) {
      final age = now - s.birth;
      if (age < 0) break;
      if (age >= s.duration) continue;
      final a = 1 - age / s.duration;
      final position = origin + s.at(age) * unit;
      final r = s.radius * unit / 238;
      if (s.flash) {
        brush.color = s.color.withValues(alpha: .7 * a);
        canvas.drawCircle(position, r * (.9 + 1.4 * (1 - a)), brush);
        continue;
      }
      final opacity = s.twinkle == null
          ? a
          : a * (.55 + .45 * math.sin(age * 28 + s.twinkle!));
      final radius = r * .65 * (.75 + .35 * a);
      brush
        ..color = s.color.withValues(alpha: opacity * .62)
        ..strokeWidth = math.max(1.1, radius);
      canvas.drawLine(
        origin + s.at(math.max(0, age - .028)) * unit,
        position,
        brush,
      );
      brush.color = s.color.withValues(alpha: opacity);
      canvas.drawCircle(position, radius, brush);
    }
  }

  @override
  bool shouldRepaint(_Fireworks old) => old.display != display;
}
