import 'dart:math' as math;
import 'package:flutter/widgets.dart';

/// Spring response with the Android damping ratio of 0.9. Times in seconds.
class WelcomeMotion {
  const WelcomeMotion(this.seconds);
  final double seconds;

  static double spring(double seconds, double period, {double damping = .9}) {
    if (seconds <= 0) return 0;
    final q = math.sqrt(1 - damping * damping);
    final t = 2 * math.pi * seconds / period;
    return 1 -
        math.exp(-damping * t) *
            (math.cos(q * t) + damping / q * math.sin(q * t));
  }

  double _quad(double delay, double duration) {
    final left = 1 - ((seconds - delay) / duration).clamp(0.0, 1.0);
    return 1 - left * left;
  }

  double get light => spring(seconds, .6);
  double get reveal => _quad(.12, 1);
  double get revealOpacity => _quad(.12, .85);
  double get wave => 1.2 * _quad(.15, 2);
  double get waveOpacity => .8 * _quad(.15, 1.8);
  double get logo => spring(seconds - .3, .9);
  double get button => spring(seconds - .7, .78).clamp(0.0, 1.0);
  double get center => .4425 + .0575 * logo;
  double get noiseTime => 2 - (seconds % 4 - 2).abs();

  Rect logoBounds(
    Size size,
    double aspect, [
    LanguageMotion language = const LanguageMotion(0, false),
  ]) {
    final width =
        math.min(size.width * .95, size.width >= 600 ? 380.0 : 330.0) *
        (.848 + .152 * logo) *
        language.logoScale;
    return Rect.fromCenter(
      center: Offset(
        size.width / 2,
        size.height * (.41 + (1 - logo) * 234 / 2608) + language.logoY,
      ),
      width: width,
      height: width / aspect,
    );
  }
}

class LanguageMotion {
  const LanguageMotion(this.progress, this.back);
  final double progress;
  double get ms => back
      ? (1 - Curves.fastOutSlowIn.transform(1 - progress)) * 1000
      : progress * 1500;
  final bool back;
  static const _enter = Cubic(.32, .94, .6, 1);
  static const _shape = Cubic(.35, .55, .4, 1);
  double part(double start, double length, [Curve curve = _enter]) =>
      curve.transform(((ms - start) / length).clamp(0.0, 1.0));
  double get background => back ? ms / 1000 : ms / 1500;
  double get exit => back ? 1 - background : 0;
  double get page => back ? (1 - exit * 1.15).clamp(0.0, 1.0) : part(0, 430);
  double get heading => back ? page : page * part(40, 200, Curves.easeOut);
  double get offset =>
      back ? exit * .62 : 1 - part(0, 780, const Cubic(.17, .89, .32, 1));
  double get action => back ? page : page * part(100, 200);
  double get card => back ? ms / 1000 : part(0, 780, _shape);
  double get handoff => ((exit - .72) / .28).clamp(0.0, 1.0);
  double get next => back ? page : page * part(300, 280, Curves.easeOutQuart);

  // The logo has already left the screen while the light field is fading.
  // On return give the language heading 90 ms to move out of the way.
  double get _returnMs => (1 - progress) * 520 - 90;
  double _logo(double delay, double duration) => back
      ? 1 - _enter.transform((_returnMs / duration).clamp(0.0, 1.0))
      : part(delay, duration);
  double get logoOpacity => 1 - _logo(83, 280);
  double get logoScale => 1 + .1 * _logo(233, 330);
  double get logoBlur => 80 * _logo(167, 250);
  double get logoY =>
      -199 *
      (back
          ? 1 - WelcomeMotion.spring(_returnMs / 1000, .8)
          : WelcomeMotion.spring((ms - 83) / 1000, .8));
}
