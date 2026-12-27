import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'mesh.dart';
import 'motion.dart';

class WelcomeBackdrop extends StatefulWidget {
  const WelcomeBackdrop({
    super.key,
    required this.code,
    required this.label,
    required this.buttonBottom,
    required this.diameter,
    this.button,
    this.settled = false,
    this.language = const LanguageMotion(0, false),
  });
  final String code, label;
  final Widget? button;
  final bool settled;
  final LanguageMotion language;
  final double buttonBottom, diameter;

  @override
  State<WelcomeBackdrop> createState() => _BackdropState();
}

class _BackdropState extends State<WelcomeBackdrop>
    with SingleTickerProviderStateMixin {
  final _mesh = WelcomeMesh();
  final _time = ValueNotifier<double>(0);
  final _button = ValueNotifier<double>(0);
  late final Ticker _ticker;
  Duration _previous = Duration.zero;
  _Artwork? _art;
  int _generation = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.settled) {
      _time.value = 2.2;
      _button.value = 1;
    }
    _ticker = createTicker(_step);
    unawaited(_load());
  }

  Future<void> _load() async {
    final request = ++_generation;
    final result = await _Artwork.load(widget.code);
    if (!mounted || request != _generation) {
      result?.dispose();
      return;
    }
    _art?.dispose();
    setState(() {
      _art = result;
      _loading = false;
    });
  }

  void _step(Duration elapsed) {
    // A delayed first frame must advance the mask, logo, button and shadow
    // together. Cap later jumps when the renderer has been paused.
    final dt =
        (elapsed - _previous).inMicroseconds / Duration.microsecondsPerSecond;
    _previous = elapsed;
    if (dt <= 0) return;
    final t = _time.value;
    _time.value = t < 2.2 ? math.min(t + dt, 2.2) : t + math.min(dt, .05);
    if (t < 2.2) _button.value = WelcomeMotion(_time.value).button;
  }

  @override
  void didUpdateWidget(WelcomeBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ticker.stop();
      _previous = Duration.zero;
      _time.value = 2.2;
      _button.value = 1;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _button.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final backdrop = Semantics(
      image: true,
      label: widget.label,
      child: RepaintBoundary(
        child: _loading
            ? ColoredBox(
                color: media.disableAnimations
                    ? const Color(0xfff7f7f7)
                    : const Color(0xff000000),
              )
            : CustomPaint(
                key: ValueKey(
                  _art == null ? 'welcome-fallback' : 'welcome-shader',
                ),
                painter: _BackdropPainter(
                  _mesh,
                  widget.language,
                  _time,
                  _art,
                  media.devicePixelRatio,
                  widget.buttonBottom,
                  widget.diameter,
                  (media.padding.left - media.padding.right) / 2,
                ),
                willChange: !media.disableAnimations,
                child: _art != null
                    ? const SizedBox.expand()
                    : Opacity(
                        opacity: widget.language.logoOpacity,
                        child: Align(
                          alignment: const Alignment(0, -.18),
                          child: Image.asset(
                            'assets/images/nexio_wordmark_${widget.code}_logo.webp',
                            color: const Color(0xff454367),
                            width: media.size.width >= 600 ? 380 : 330,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
              ),
      ),
    );
    if (widget.button == null) return backdrop;
    return Stack(
      fit: StackFit.expand,
      children: [
        backdrop,
        Positioned(
          left: media.padding.left,
          right: media.padding.right,
          bottom: widget.buttonBottom,
          child: Center(
            child: ValueListenableBuilder<double>(
              valueListenable: _button,
              child: widget.button,
              builder: (_, value, child) => IgnorePointer(
                ignoring: value == 0,
                child: Opacity(
                  opacity: value,
                  child: Transform.scale(scale: .8 + .2 * value, child: child),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Keep the sampler images alive for the lifetime of the shader. When a
/// renderer lacks custom shaders, the vertex colors and wordmark still work.
class _Artwork {
  const _Artwork(this.effect, this.stamp, this.logo, this.distance);
  final ui.FragmentShader effect, stamp;
  final ui.Image logo, distance;

  static Future<ui.Image> _image(String file) async {
    final data = await rootBundle.load(file);
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  static Future<_Artwork?> load(String code) async {
    ui.FragmentShader? effect, stamp;
    ui.Image? logo, distance;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/welcome.frag',
      );
      effect = program.fragmentShader();
      stamp = (await ui.FragmentProgram.fromAsset(
        'assets/shaders/wordmark.frag',
      )).fragmentShader();
      final prefix = 'assets/images/nexio_wordmark_$code';
      logo = await _image('${prefix}_logo.webp');
      distance = await _image('${prefix}_udf.webp');
      stamp
        ..setImageSampler(1, logo)
        ..setImageSampler(2, distance);
      return _Artwork(effect, stamp, logo, distance);
    } catch (_) {
      stamp?.dispose();
      effect?.dispose();
      logo?.dispose();
      distance?.dispose();
      return null;
    }
  }

  void dispose() {
    stamp.dispose();
    effect.dispose();
    logo.dispose();
    distance.dispose();
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(
    this.mesh,
    this.language,
    this.time,
    this.art,
    this.density,
    this.bottom,
    this.diameter,
    this.shift,
  ) : super(repaint: time);
  final WelcomeMesh mesh;
  final LanguageMotion language;
  final ValueNotifier<double> time;
  final _Artwork? art;
  final double density, bottom, diameter, shift;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final motion = WelcomeMotion(time.value);
    final effects = art;
    if (effects == null) {
      mesh.draw(canvas, size, time.value, motion.light, language.background);
      return;
    }
    // Rasterize the diffuse field at 30% physical resolution. The wordmark
    // and its distance texture are sampled at full device resolution.
    final factor = math.min(.3 * density, 960 / size.longestSide);
    final width = math.max(1, (size.width * factor).round());
    final height = math.max(1, (size.height * factor).round());
    final recorder = ui.PictureRecorder();
    final field = Canvas(recorder);
    mesh.draw(
      field,
      Size(width.toDouble(), height.toDouble()),
      time.value,
      motion.light,
      language.background,
    );
    final picture = recorder.endRecording();
    final texture = picture.toImageSync(width, height);
    picture.dispose();
    final effect = effects.effect;
    final tint = mesh.lights.colors.first;
    final logo = effects.logo;
    final rect = motion.logoBounds(size, logo.width / logo.height, language);
    final uniforms = [
      width.toDouble(),
      height.toDouble(),
      motion.noiseTime,
      motion.center,
      motion.wave,
      motion.waveOpacity,
      motion.reveal,
      motion.revealOpacity,
      (size.width / 2 + shift) * factor,
      (size.height - bottom - diameter / 2) * factor,
      diameter * (.8 + .2 * motion.button) * .5 * factor,
      motion.button,
      tint.r,
      tint.g,
      tint.b,
    ];
    final detail = [
      size.width,
      size.height,
      motion.reveal,
      motion.revealOpacity,
      motion.center,
      rect.left,
      rect.top,
      rect.width,
      rect.height,
      1 / logo.width,
      1 / logo.height,
      motion.logo.clamp(0.0, 1.0) * language.logoOpacity,
    ];
    try {
      for (int i = 0; i < uniforms.length; i++) {
        effect.setFloat(i, uniforms[i]);
      }
      effect.setImageSampler(0, texture);
      final post = ui.PictureRecorder();
      final region = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
      Canvas(post).drawRect(region, Paint()..shader = effect);
      final layer = post.endRecording();
      final background = layer.toImageSync(width, height);
      layer.dispose();
      canvas.drawImageRect(
        background,
        region,
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      );
      background.dispose();
      if (motion.logo <= 0 || language.logoOpacity == 0) return;
      final stamp = effects.stamp;
      for (int i = 0; i < detail.length; i++) {
        stamp.setFloat(i, detail[i]);
      }
      stamp.setImageSampler(0, texture);
      final paint = Paint()..shader = stamp;
      final blur = language.logoBlur / density;
      if (blur > .1) {
        paint.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
      }
      canvas.drawRect(rect, paint);
    } finally {
      texture.dispose();
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      language != old.language ||
      art != old.art ||
      time != old.time ||
      density != old.density ||
      bottom != old.bottom ||
      diameter != old.diameter ||
      shift != old.shift;
}
