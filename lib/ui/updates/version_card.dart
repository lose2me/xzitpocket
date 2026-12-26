import 'dart:async';
import 'dart:math' as math;
import '../../data/updates/controller.dart';
import '../../data/updates/history.dart';
import '../kit.dart';

class VersionCard extends StatefulWidget {
  const VersionCard({
    super.key,
    required this.updates,
    required this.history,
    required this.open,
  });
  final UpdateController updates;
  final ReleaseHistory? history;
  final VoidCallback open;
  @override
  State<VersionCard> createState() => _VersionState();
}

class _VersionState extends State<VersionCard> with TickerProviderStateMixin {
  late final enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final sheen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  Timer? next;
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final skip = MediaQuery.disableAnimationsOf(context);
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    next?.cancel();
    if (skip || !visible) {
      enter.value = 1;
      sheen.value = 1;
    } else {
      if (!started) enter.forward();
      scheduleSheen();
    }
    started = true;
  }

  void scheduleSheen() {
    next = Timer(const Duration(seconds: 8), () {
      sheen.forward(from: 0).then((_) {
        if (mounted) scheduleSheen();
      });
    });
  }

  @override
  void dispose() {
    next?.cancel();
    enter.dispose();
    sheen.dispose();
    super.dispose();
  }

  Animation<double> segment(int start, int duration) => enter.drive(
    CurveTween(
      curve: Interval(
        start / 1100,
        (start + duration) / 1100,
        curve: Curves.fastOutSlowIn,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final version = widget.updates.current;
    final hero = version.parts.take(2).join('.');
    final summary = widget.history;
    final card = Color.lerp(
      context.card,
      context.accent,
      context.dark ? .12 : .08,
    )!;
    final lift = segment(80, 520);
    final title = version.tag.replaceFirst(RegExp(r'^[vV]'), '');
    final body = Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        Row(
          spacing: 10,
          children: [
            Container(
              width: 38,
              height: 38,
              clipBehavior: Clip.antiAlias,
              decoration: ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(11),
                  side: BorderSide(
                    color: context.ink.withValues(alpha: .10),
                    width: .8,
                  ),
                ),
              ),
              child: Image.asset(
                'assets/images/about_app_icon.webp',
                cacheWidth: 114,
                fit: BoxFit.cover,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    context.tr('Nexio课程表'),
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.24,
                      letterSpacing: -.1,
                      fontWeight: FontWeight.w600,
                      color: context.ink.withValues(alpha: .9),
                    ),
                  ),
                  Text(
                    'v$title',
                    style: TextStyle(
                      fontSize: 11.5,
                      letterSpacing: .3,
                      fontWeight: FontWeight.w500,
                      color: context.summaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        FadeTransition(
          opacity: lift,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .18),
              end: Offset.zero,
            ).animate(lift),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Semantics(
                    label: 'V $hero',
                    excludeSemantics: true,
                    child: ClipRect(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            'V ',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w500,
                              letterSpacing: .5,
                              color: context.ink.withValues(alpha: .34),
                            ),
                          ),
                          for (final (i, ch) in hero.split('').indexed)
                            _Digit(
                              ch,
                              segment(120 + math.min(i, 16) * 30, 440),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  summary == null
                      ? ''
                      : '${context.tr('上游')} ${summary.date} ${context.fmt('共 %d 项', [summary.count])}',
                  style: TextStyle(
                    color: context.ink.withValues(alpha: .42),
                    fontSize: 12,
                    letterSpacing: .4,
                  ),
                ),
              ],
            ),
          ),
        ),
        _CardFooter(widget.updates, widget.open),
      ],
    );
    return FadeTransition(
      opacity: segment(0, 520),
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .05),
          end: Offset.zero,
        ).animate(segment(0, 520)),
        child: LayoutBuilder(
          builder: (c, box) => RepaintBoundary(
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(20),
              child: CustomPaint(
                painter: _CardLight(enter, sheen, card, c.ink, c.dark),
                child: Container(
                  constraints: BoxConstraints(minHeight: box.maxWidth),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 20,
                  ),
                  child: body,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit(this.text, this.rise);
  final String text;
  final Animation<double> rise;
  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: rise,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(rise),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 64,
          letterSpacing: -1.5,
          fontWeight: FontWeight.bold,
          height: 1.12,
        ),
      ),
    ),
  );
}

class _CardFooter extends StatelessWidget {
  const _CardFooter(this.controller, this.open);
  final UpdateController controller;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final checking = controller.stage == UpdateStage.checking;
    final available = controller.release != null && !checking;
    final status = checking
        ? '检查中…'
        : available
        ? '发现新版本'
        : '暂无更新';
    final chip = SoftGlass(
      radius: 24,
      material: context.glass,
      blur: 8,
      tint:
          (available
                  ? context.accent
                  : context.dark
                  ? const Color(0xff242424)
                  : const Color(0xfffafafa))
              .withValues(alpha: available ? .96 : .76),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            if (checking)
              SizedBox.square(
                dimension: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.7,
                  color: context.accent,
                ),
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: available
                      ? Colors.white
                      : context.ink.withValues(alpha: .30),
                ),
                child: const SizedBox.square(dimension: 5),
              ),
            Flexible(
              child: Text(
                context.tr(status),
                style: TextStyle(
                  fontSize: 14,
                  height: 1.36,
                  color: available
                      ? Colors.white
                      : context.ink.withValues(alpha: .85),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final action = NexioPress(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            Flexible(
              child: Text(
                context.tr('更新日志'),
                style: TextStyle(fontSize: 13.5, color: context.summaryColor),
              ),
            ),
            NexioIcon(
              NexioSymbol.chevronForward,
              size: 16,
              color: context.summaryColor,
            ),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (c, box) {
        final min = Strings.of(c) == 4 ? 264 : 202;
        if (box.maxWidth < min * MediaQuery.textScalerOf(c).scale(14) / 14) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [chip, action],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: chip),
            Flexible(child: action),
          ],
        );
      },
    );
  }
}

class _CardLight extends CustomPainter {
  _CardLight(this.enter, this.sheen, this.fill, this.ink, this.dark)
    : super(repaint: Listenable.merge([enter, sheen]));
  final Animation<double> enter, sheen;
  final Color fill, ink;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width, h = size.height;
    canvas.drawRect(rect, Paint()..color = fill);
    final reveal = ((enter.value * 1100 - 100) / 1000).clamp(0.0, 1.0);
    final grid = Paint()
      ..strokeWidth = .6
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          ink.withValues(alpha: dark ? .05 : .035),
          ink.withValues(alpha: 0),
        ],
      ).createShader(rect);
    void line(Offset a, Offset b, double t) {
      final strength = (reveal * 2 - t).clamp(0.0, 1.0);
      if (strength == 0) return;
      grid.color = Colors.white.withValues(alpha: strength);
      canvas.drawLine(a, b, grid);
    }

    for (var x = w - 20; x > w * .46; x -= 20) {
      line(Offset(x, 0), Offset(x, h * .78), (w - x) / (w * .54));
    }
    for (var y = 20.0; y < h * .78; y += 20) {
      line(Offset(w * .46, y), Offset(w, y), y / (h * .78));
    }
    final phase = enter.value < 1
        ? Curves.fastOutSlowIn.transform(enter.value)
        : sheen.value;
    if (phase > 0 && phase < 1) {
      final band = w * .55;
      final x = -band + (w + band * 2) * phase;
      final gradient = LinearGradient(
        colors: [
          const Color(0x00ffffff),
          Colors.white.withValues(alpha: dark ? .06 : .10),
          const Color(0x00ffffff),
        ],
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = gradient.createShader(
            Rect.fromLTWH(x - band, 0, band * 2, h),
          ),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(.4), const Radius.circular(20)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = ink.withValues(alpha: dark ? .10 : .06),
    );
  }

  @override
  bool shouldRepaint(_CardLight old) =>
      fill != old.fill || ink != old.ink || dark != old.dark;
}
