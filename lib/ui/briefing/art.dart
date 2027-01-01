import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../../domain/day_calendar.dart';

part 'palette.dart';
part 'festivals.dart';
part 'observances.dart';
part 'terms.dart';

const _white = Color(0xffffffff);
const _black = Color(0xff000000);
const _degree = pi / 180;

class BriefingArt extends StatefulWidget {
  const BriefingArt({
    super.key,
    required this.motifs,
    required this.dark,
    required this.day,
    required this.total,
    required this.active,
  });
  static const reserve = 76.0;

  final List<DayMotif> motifs;
  final int day, total;
  final bool dark, active;

  @override
  State<BriefingArt> createState() => _BriefingArtState();
}

class _BriefingArtState extends State<BriefingArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController phase;
  ScrollPosition? _scroll;
  bool _visible = true, _checking = false;

  @override
  void initState() {
    super.initState();
    phase = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_checkVisibility);
      _scroll = scroll?..addListener(_checkVisibility);
      _visible = true;
    }
    _checkVisibility();
    _play();
  }

  @override
  void didUpdateWidget(BriefingArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.motifs, oldWidget.motifs)) phase.value = 0;
    _checkVisibility();
    _play();
  }

  // A SliverList keeps its leading card alive beyond the viewport. Check
  // after layout so a restored offset and a drag see the same geometry.
  void _checkVisibility() {
    if (_scroll == null || _checking) return;
    _checking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checking = false;
      if (!mounted || _scroll == null) return;
      final box = context.findRenderObject()! as RenderBox;
      final viewport = _scroll!.context.storageContext.findRenderObject();
      final y = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final visible = y < _scroll!.viewportDimension && y + box.size.height > 0;
      if (visible == _visible) return;
      _visible = visible;
      _play();
    });
  }

  void _play() {
    if (!widget.active ||
        !_visible ||
        MediaQuery.disableAnimationsOf(context)) {
      if (phase.isAnimating) phase.stop();
      if (phase.value == 0) phase.value = .26 / widget.motifs.length;
    } else if (!phase.isAnimating) {
      phase.repeat(period: Duration(seconds: 12 * widget.motifs.length));
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_checkVisibility);
    phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final single = widget.motifs.length == 1;
    // Most days have only one illustration. Keep its wash and halo static
    // and invalidate only the card's trailing edge on animation frames.
    return ClipRect(
      child: CustomPaint(
        painter: single
            ? _Wash(_palette(widget.motifs.single, widget.dark))
            : null,
        child: Align(
          alignment: Alignment.centerRight,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(single ? 108 : double.infinity, double.infinity),
              painter: _MotifPainter(widget, phase),
            ),
          ),
        ),
      ),
    );
  }
}

double _radius(Size size) => min(size.height * .42, BriefingArt.reserve / 2.4);
Offset _center(Size size, double r) =>
    Offset(size.width - r * 1.2, size.height * .5);

class _Wash extends CustomPainter {
  const _Wash(this.colors);
  final _Palette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final p = colors;
    final r = _radius(size);
    final center = _center(size, r);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(size.width * .15, 0),
        size.bottomRight(Offset.zero),
        [
          p.wash.withValues(alpha: 0),
          p.wash.withValues(alpha: p.washAlpha * .45),
          p.wash.withValues(alpha: p.washAlpha),
        ],
        const [0, .5, 1],
      );
    canvas.drawRect(Offset.zero & size, paint);
    paint.shader = ui.Gradient.radial(center, r * 1.9, [
      p.accent.withValues(alpha: p.dark ? .30 : .24),
      // Fade the accent itself. Interpolating to transparent black leaves
      // a grey ring around the illustration on Impeller.
      p.accent.withValues(alpha: 0),
    ]);
    canvas.drawCircle(center, r * 1.9, paint);
  }

  @override
  bool shouldRepaint(_Wash old) => colors != old.colors;
}

class _MotifPainter extends CustomPainter {
  _MotifPainter(this.art, this.phase) : super(repaint: phase);
  final BriefingArt art;
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    final count = art.motifs.length;
    final position = phase.value * count;
    final i = position.floor() % count;
    final local = position % 1;
    final fade = count == 1 ? 1.0 : min(1.0, (1 - local) / .035);
    final r = _radius(size);
    final center = _center(size, r);
    final illustration = _Illustration(canvas);
    void draw(int index, double t, double opacity) {
      if (opacity <= .01) return;
      final motif = art.motifs[index];
      final palette = _palette(motif, art.dark);
      if (opacity < .99) {
        canvas.saveLayer(
          Offset.zero & size,
          Paint()..color = _white.withValues(alpha: opacity),
        );
      }
      if (count > 1) _Wash(palette).paint(canvas, size);
      final motion = _Motion(t);
      if (DayMotif.terms.contains(motif) && motif != DayMotif.qingming) {
        illustration.drawSolarTermMotif(motif, center, r, palette, motion);
      } else if (motif.index >= DayMotif.laborDay.index) {
        illustration.drawObservanceMotif(motif, center, r, palette, motion);
      } else {
        illustration.drawFestiveMotif(
          motif,
          center,
          r,
          palette,
          motion,
          art.dark,
          art.day,
          art.total,
        );
      }
      if (opacity < .99) canvas.restore();
    }

    draw(i, local, fade);
    if (fade < 1) draw((i + 1) % count, 0, 1 - fade);
  }

  @override
  bool shouldRepaint(_MotifPainter old) =>
      old.phase != phase ||
      art.dark != old.art.dark ||
      art.day != old.art.day ||
      art.total != old.art.total ||
      !listEquals(art.motifs, old.art.motifs);
}

class _Motion {
  _Motion(this.progress);
  final double progress;
  double get progress2 => (progress * 2) % 1;
  late final double sway = sin(progress * 2 * pi);
  double get sway2 => sin(progress * 4 * pi);
  double get breath => .5 + .5 * sway;
  double get spin => progress * 360;
}

double loopEnvelope(double phase, {double fadeIn = .22, double fadeOut = .32}) {
  final t = min(phase / fadeIn, (1 - phase) / fadeOut).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double easeOut(double phase) {
  final f = 1 - phase.clamp(0.0, 1.0);
  return 1 - f * f * f;
}

extension _Matte on Color {
  Color mixWith(Color other, double t) => Color.lerp(this, other, t)!;
}

/// One paint object per style and frame. No saveLayer except for the
/// 420 ms crossfade between simultaneous observances.
class _Illustration {
  _Illustration(this.canvas);
  final Canvas canvas;
  final _fill = Paint();
  late final _gradient = Paint();
  late final _stroke = Paint()..style = PaintingStyle.stroke;

  Paint fill(Color color) => _fill..color = color;

  Paint gradient(Shader shader, [double alpha = 1]) => _gradient
    ..shader = shader
    ..color = alpha == 1 ? _white : _white.withValues(alpha: alpha);

  Paint stroke(
    Color color,
    double width, {
    StrokeCap cap = StrokeCap.butt,
    StrokeJoin join = StrokeJoin.miter,
  }) => _stroke
    ..color = color
    ..strokeWidth = width
    ..strokeCap = cap
    ..strokeJoin = join;

  void turn(double degrees, Offset pivot) {
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(degrees * _degree);
    canvas.translate(-pivot.dx, -pivot.dy);
  }
}
