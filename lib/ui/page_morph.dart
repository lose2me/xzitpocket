import 'dart:ui' as ui;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:nexio_ui/nexio_ui.dart'
    show NexioPageSlide, NexioMorphTransition;
import 'package:soft_glass/soft_glass.dart' show GlassMotion;
import 'window_corners.dart';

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

/// Keep the system's back gesture mounted. Only one of the page transition
/// and the interactive platform transform can move the route at a time.
abstract class HomeRoute<T> extends MaterialPageRoute<T> {
  HomeRoute({
    required super.builder,
    required this.animate,
    required Duration enter,
    required Duration exit,
  }) : transitionDuration = animate ? enter : Duration.zero,
       reverseTransitionDuration = animate ? exit : Duration.zero,
       super(allowSnapshotting: false);

  final bool animate;
  @override
  final Duration transitionDuration;
  @override
  final Duration reverseTransitionDuration;
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  // MaterialApp owns the first route. For subsequent routes Flutter
  // does not delegate between equal builders or unrelated result types.
  @override
  DelegatedTransitionBuilder get delegatedTransition => _behind;

  static Widget? _behind(
    BuildContext context,
    Animation<double> animation,
    Animation<double> next,
    bool allowSnapshotting,
    Widget? child,
  ) => child == null
      ? null
      : NexioPageSlide.behind(progress: next, child: child);

  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => ValueListenableBuilder<bool>(
    valueListenable: Navigator.of(context).userGestureInProgressNotifier,
    child: child,
    builder: (c, gesture, page) {
      final interactive = gesture && isCurrent;
      return NexioPageSlide.behind(
        progress: secondaryAnimation,
        child: super.buildTransitions(
          c,
          interactive ? animation : kAlwaysCompleteAnimation,
          kAlwaysDismissedAnimation,
          transition(
            c,
            animate && !interactive ? animation : kAlwaysCompleteAnimation,
            page!,
          ),
        ),
      );
    },
  );
}

/// Normal secondary pages share the panel motion. The platform gesture
/// remains in charge of interactive back, as it does on the custom routes.
class SlideRoute<T> extends HomeRoute<T> {
  SlideRoute({required super.builder, required super.animate})
    : super(
        enter: NexioPageSlide.enterDuration,
        exit: NexioPageSlide.exitDuration,
      );

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => true;

  @override
  Simulation? createSimulation({required bool forward}) =>
      animate ? NexioPageSlide.flight(animation!.value, open: forward) : null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => GlassMotion(
    motion: Listenable.merge([animation, secondaryAnimation]),
    child: super.buildPage(context, animation, secondaryAnimation),
  );

  @override
  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  ) => NexioPageSlide(
    progress: motion,
    corners: WindowCorners.of(context),
    child: child,
  );
}

class CardPageRoute<T> extends HomeRoute<T> {
  CardPageRoute({
    required super.builder,
    required this.anchor,
    required super.animate,
  }) : super(
         enter: NexioMorphTransition.openDuration,
         exit: pageReturnDuration,
       );

  final Rect anchor;

  @override
  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  ) => pageMorph(anchor: anchor, radius: 18, animation: motion, child: child);
}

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
    builder: (c, t, list) => frame(t, list!, hidden: covered && t == 1),
  );

  static Widget frame(double t, Widget child, {required bool hidden}) =>
      Offstage(
        offstage: hidden,
        child: Transform.scale(
          scale: 1 - .02 * t,
          child: ImageFiltered(
            enabled: t > 0 && t < 1,
            imageFilter: ui.ImageFilter.blur(
              sigmaX: 12 * t,
              sigmaY: 12 * t,
              tileMode: ui.TileMode.mirror,
            ),
            child: child,
          ),
        ),
      );
}

/// The tablet tabs and the setup steps share the same short cross-fade.
class PaneFade extends StatelessWidget {
  const PaneFade(
    this.visibility, {
    super.key,
    required this.child,
    this.shrink = .02,
  });

  static const duration = Duration(milliseconds: 270);
  final double visibility, shrink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final blur = (1 - visibility) * 8;
    return Opacity(
      opacity: visibility,
      child: Transform.scale(
        scale: 1 - shrink * (1 - visibility),
        child: ImageFiltered(
          enabled: visibility > 0 && blur > .01,
          imageFilter: ui.ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.clamp,
          ),
          child: child,
        ),
      ),
    );
  }
}
