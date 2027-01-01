import 'dart:math' as math;
import 'kit.dart';

/// Shared by Today and the week grid. Only the clock overlay moves per minute.
class TimelineAxis extends StatelessWidget {
  const TimelineAxis({
    super.key,
    required this.rail,
    required this.hour,
    required this.ink,
    required this.dark,
  });

  final double rail, hour;
  final Color ink;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final label = TextStyle(
      fontSize: 11,
      height: 1.1,
      letterSpacing: -.15,
      color: context.actionColor,
    );
    return IgnorePointer(
      child: CustomPaint(
        painter: _Grid(ink, dark, rail),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int h = 0; h < 24; h++)
              SizedBox(
                height: hour,
                width: rail,
                child: Padding(
                  padding: const EdgeInsets.only(top: 1, right: 3),
                  child: Text(
                    hm(h * 60),
                    style: label,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Grid extends CustomPainter {
  const _Grid(this.ink, this.dark, this.rail);
  final Color ink;
  final bool dark;
  final double rail;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = ink.withValues(alpha: dark ? .09 : .05)
      ..strokeWidth = 1;
    for (int i = 0; i <= 24; i++) {
      final y = (size.height * i / 24).clamp(.5, size.height - .5);
      canvas.drawLine(Offset(rail + 2, y), Offset(size.width, y), pen);
    }
    pen.color = ink.withValues(alpha: dark ? .16 : .12);
    canvas.drawLine(Offset(rail, 0), Offset(rail, size.height), pen);
  }

  @override
  bool shouldRepaint(_Grid old) =>
      ink != old.ink || dark != old.dark || rail != old.rail;
}

class TimelineNow extends StatelessWidget {
  const TimelineNow({
    super.key,
    required this.visible,
    required this.rail,
    required this.minute,
    required this.y,
    this.inset = 0,
  });
  final bool visible;
  final double rail, y, inset;
  final int minute;

  @override
  Widget build(BuildContext context) {
    // Compose rounds the offset and height separately to physical pixels.
    final scale = MediaQuery.devicePixelRatioOf(context);
    double snap(double dp) => (dp * scale).round() / scale;
    final top = math.max(0.0, snap(y - 8));
    return Positioned(
      top: top,
      left: inset + 2,
      right: 0,
      height: 16,
      child: TweenAnimationBuilder<double>(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.fastOutSlowIn,
        tween: Tween(end: visible ? 1 : 0),
        builder: (context, opacity, child) => opacity <= .01
            ? const SizedBox.shrink()
            : Opacity(opacity: opacity, child: child),
        child: IgnorePointer(
          child: Stack(
            children: [
              Positioned(
                left: rail - 2,
                right: 0,
                top: math.max(0, snap(y - .75) - top),
                height: snap(1.5),
                child: ColoredBox(
                  color: context.scheduleAccent.withValues(alpha: .85),
                ),
              ),
              Container(
                width: rail - 2,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.scheduleAccent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    hm(minute),
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.1,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
