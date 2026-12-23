import 'dart:ui' as ui;
import 'kit.dart';

const pageReturnDuration = Duration(milliseconds: 490);

Widget pageMorph({
  Key? key,
  required Rect anchor,
  required double radius,
  required Animation<double> animation,
  required Widget child,
}) => NexioMorphTransition(
  key: key,
  anchor: anchor,
  animation: animation,
  sourceRadius: radius,
  targetRadius: 0,
  child: FadeTransition(
    opacity: animation.drive(
      CurveTween(curve: const Interval(0, .27, curve: Curves.easeOut)),
    ),
    child: RepaintBoundary(child: child),
  ),
);

/// Keep the original scrollable mounted. Once the new page covers it,
/// neither the list nor the blur needs to paint.
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({
    super.key,
    required this.covered,
    required this.animate,
    required this.child,
  });
  final bool covered, animate;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: covered ? 1 : 0),
    duration: animate ? const Duration(milliseconds: 320) : Duration.zero,
    curve: Curves.easeOutCubic,
    child: RepaintBoundary(child: child),
    builder: (c, t, list) => Offstage(
      offstage: covered && t == 1,
      child: Transform.scale(
        scale: 1 - .02 * t,
        child: ImageFiltered(
          enabled: t > 0 && t < 1,
          imageFilter: ui.ImageFilter.blur(
            sigmaX: 12 * t,
            sigmaY: 12 * t,
            tileMode: ui.TileMode.mirror,
          ),
          child: list,
        ),
      ),
    ),
  );
}
