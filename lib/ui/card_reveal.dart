import 'dart:ui' as ui;
import 'kit.dart';

/// All cards in one sheet share a clock. Lazy children first built after
/// the entrance animation see the final state, even after a long scroll.
class CardReveal extends AnimatedWidget {
  const CardReveal({
    super.key,
    required Animation<double> clock,
    required this.index,
    required this.child,
  }) : super(listenable: clock);

  static const _delay = 120, _step = 56, _enter = 260;
  static const enterDuration = Duration(milliseconds: _enter);
  static const firstDuration = Duration(milliseconds: _delay + _enter);
  static const firstCurve = Interval(
    _delay / (_delay + _enter),
    1,
    curve: Curves.fastOutSlowIn,
  );
  static const exitDuration = Duration(milliseconds: 200);
  static const duration = Duration(milliseconds: _delay + 6 * _step + _enter);

  final int index;
  final Widget child;

  double get progress {
    final elapsed =
        (listenable as Animation<double>).value * duration.inMilliseconds;
    final t = (elapsed - _delay - index * _step) / _enter;
    return Curves.fastOutSlowIn.transform(t.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) => frame(progress, child);

  static Widget frame(double t, Widget child) {
    final blur = 12 * (1 - t);
    return Opacity(
      opacity: t,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(.97 + .03 * t, .97 + .03 * t, 1)
          ..setTranslationRaw(0, (1 - t) * 8, 0),
        child: ImageFiltered(
          enabled: t > 0 && t < 1,
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: child,
        ),
      ),
    );
  }
}
