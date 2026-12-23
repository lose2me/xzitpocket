part of '../onboarding.dart';

/// Only used on first launch. The incoming home keeps its state when the
/// spring settles. Changing the system motion preference skips both clocks.
class FirstLaunch extends StatelessWidget {
  const FirstLaunch({super.key, required this.onboarded, required this.home});

  final bool onboarded;
  final Widget home;

  static double _spring(double t) =>
      t >= 1 ? 1 : WelcomeMotion.spring(t, 2 * math.pi / 10.5, damping: .65);
  static double _fade(double t) => math.sin(t.clamp(0.0, 1.0) * math.pi / 2);

  static Widget _transition(Widget child, Animation<double> clock) {
    final welcome = child is Welcome;
    return AnimatedBuilder(
      animation: clock,
      child: child,
      builder: (context, page) {
        final skip = MediaQuery.disableAnimationsOf(context);
        final p = skip
            ? (clock.status == AnimationStatus.reverse ? 0.0 : 1.0)
            : clock.value;
        final scaleBy = _spring(welcome ? 1 - p : p);
        final opacity = welcome
            ? 1 - _fade(1 - p)
            : _fade((p * 700 - 60) / 230);
        final blur = scaleBy * 8;
        return IgnorePointer(
          ignoring: clock.status == AnimationStatus.reverse || opacity < .8,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: welcome ? 1 - .2 * scaleBy : 1.36 - .36 * scaleBy,
              child: ClipRRect(
                clipBehavior: p == 1 ? Clip.none : Clip.antiAlias,
                borderRadius: BorderRadius.circular(32),
                child: welcome
                    ? ImageFiltered(
                        enabled: blur > .01,
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: blur,
                          sigmaY: blur,
                          tileMode: TileMode.clamp,
                        ),
                        child: page,
                      )
                    : page,
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _layers(Widget? current, List<Widget> previous) =>
      Stack(fit: StackFit.expand, children: [?current, ...previous]);

  @override
  Widget build(BuildContext context) {
    final skip = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: AnimatedSwitcher(
        duration: skip ? Duration.zero : const Duration(milliseconds: 700),
        reverseDuration: skip
            ? Duration.zero
            : const Duration(milliseconds: 360),
        layoutBuilder: _layers,
        transitionBuilder: _transition,
        child: onboarded ? home : const Welcome(),
      ),
    );
  }
}
