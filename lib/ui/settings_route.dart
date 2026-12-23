import 'kit.dart';
import 'page_morph.dart';

/// The header button opens a full page while the platform still owns back
/// gestures and the transitions of any further pages pushed on top of it.
class SettingsRoute extends MaterialPageRoute<void> {
  SettingsRoute({
    required super.builder,
    required this.source,
    required this.initial,
    required this.animate,
  }) : super(allowSnapshotting: false);

  final GlobalKey source;
  final Rect initial;
  final bool animate;

  @override
  Duration get transitionDuration =>
      animate ? NexioMorphTransition.openDuration : Duration.zero;
  @override
  Duration get reverseTransitionDuration =>
      animate ? pageReturnDuration : Duration.zero;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final navigator = Navigator.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: navigator.userGestureInProgressNotifier,
      child: child,
      builder: (context, gesture, page) {
        // A system swipe already has its own transform. Keep the platform's
        // detector mounted and give it the real clock only during the swipe.
        final platformMotion = gesture && isCurrent;
        final reveal = animate && !platformMotion
            ? animation
            : kAlwaysCompleteAnimation;
        return super.buildTransitions(
          context,
          platformMotion ? animation : kAlwaysCompleteAnimation,
          secondaryAnimation,
          Stack(
            fit: StackFit.expand,
            children: [
              FadeTransition(
                opacity: reveal,
                child: const ColoredBox(color: Color(0x29000000)),
              ),
              pageMorph(
                key: const ValueKey('settings-morph'),
                anchor: entryAnchor(source.currentContext) ?? initial,
                animation: reveal,
                radius: initial.height / 2,
                child: page!,
              ),
            ],
          ),
        );
      },
    );
  }
}
