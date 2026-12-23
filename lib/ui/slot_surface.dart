import 'package:flutter/physics.dart';
import 'chrome.dart';
import 'kit.dart';

/// Shared geometry and material of the add marker and drag destination.
class SlotCurve extends Curve {
  static final move = SlotCurve._(.95, 800);
  static final snap = SlotCurve._(.82, 1000);
  SlotCurve._(double ratio, double stiffness)
    : spring = SpringSimulation(
        SpringDescription.withDampingRatio(
          mass: 1,
          stiffness: stiffness,
          ratio: ratio,
        ),
        0,
        1,
        0,
      );
  final SpringSimulation spring;
  @override
  double transformInternal(double t) => spring.x(t * .32);
}

class SlotSurface extends StatelessWidget {
  const SlotSurface(this.style, {super.key, this.landing = false});
  final bool landing;
  final Json style;

  @override
  Widget build(BuildContext context) {
    final chrome = ScheduleChrome(context, style);
    final glass =
        style.str('wallpaper').isNotEmpty && style.flag('cardGlass', true);
    final dynamicColor = context.model.prefs.flag('monet');
    const grey = Color(0xff9e9e9e);
    final foreground = glass
        ? chrome.ink.withValues(alpha: chrome.dark ? .64 : .5)
        : dynamicColor
        ? context.secondary
        : grey.withValues(alpha: .5);
    final radius = style.real('radius', 10).clamp(0.0, 48.0);
    final bar = SizedBox(
      width: 22,
      height: 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: foreground,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
    final plus = landing
        ? const SizedBox.expand()
        : LayoutBuilder(
            builder: (_, box) => Stack(
              alignment: Alignment.center,
              fit: StackFit.expand,
              children: [
                Center(
                  child: NexioIcon(
                    NexioSymbol.add,
                    color: foreground,
                    size: (box.maxHeight - 14).clamp(8, 22),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: bar,
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: bar,
                  ),
                ),
              ],
            ),
          );
    return Padding(
      padding: const EdgeInsets.all(2),
      child: glass
          ? ScheduleGlass(
              shared: landing,
              style: style,
              radius: radius,
              tint: !landing
                  ? chrome.surface(style, highlight: true)
                  : (dynamicColor
                            ? context.card
                            : chrome.dark
                            ? const Color(0xff242424)
                            : const Color(0xfff0f0f0))
                        .withValues(alpha: chrome.dark ? .64 : .5),
              child: plus,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                color: (dynamicColor ? context.accent : grey).withValues(
                  alpha: chrome.dark ? .13 : .15,
                ),
                borderRadius: BorderRadius.circular(radius),
              ),
              child: plus,
            ),
    );
  }
}
