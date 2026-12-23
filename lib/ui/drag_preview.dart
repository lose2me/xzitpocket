import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/physics.dart';
import '../domain/grid.dart';
import 'kit.dart';
import 'slot_surface.dart';

typedef CourseDrop = ({int week, Slot slot, Rect origin, Rect bounds});

/// The position under the finger stays independent of the snapped time.
/// Rebuild only the clock and destination, never the whole week on a move.
class DragClock extends StatelessWidget {
  const DragClock({super.key, required this.target, required this.child});
  final ValueListenable<CourseDrop?> target;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        top: -22,
        left: -14,
        right: -14,
        height: 18,
        child: ValueListenableBuilder(
          valueListenable: target,
          builder: (context, drop, _) {
            final span = drop?.slot.range;
            if (span == null) return const SizedBox.shrink();
            return Center(
              child: SoftGlass(
                radius: 9,
                shadow: false,
                trackPointer: false,
                material: context.glass,
                tint: context.dark
                    ? const Color(0xd62a2a2a)
                    : const Color(0xc2fafafa),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      hm(span.start),
                      key: const ValueKey('drag-start-time'),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: context.ink,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class CourseLanding extends StatelessWidget {
  const CourseLanding({
    super.key,
    required this.target,
    required this.week,
    required this.style,
  });
  final ValueListenable<CourseDrop?> target;
  final int week;
  final Json style;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: target,
    builder: (context, drop, _) {
      if (drop == null || drop.week != week) {
        return const Positioned.fill(child: SizedBox.shrink());
      }
      final animate = !MediaQuery.disableAnimationsOf(context);
      return TweenAnimationBuilder<Rect?>(
        tween: RectTween(
          begin: animate ? drop.origin : drop.bounds,
          end: drop.bounds,
        ),
        duration: animate ? const Duration(milliseconds: 320) : Duration.zero,
        curve: SlotCurve.move,
        builder: (_, box, child) =>
            Positioned.fromRect(rect: box!, child: child!),
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: animate
                ? const Duration(milliseconds: 200)
                : Duration.zero,
            builder: (_, opacity, child) =>
                Opacity(opacity: opacity, child: child),
            child: SlotSurface(
              style,
              landing: true,
              key: const ValueKey('drag-landing'),
            ),
          ),
        ),
      );
    },
  );
}

/// The child keeps its final layout during the spring. This keeps the
/// label stable even across two weeks with a different number of columns.
class SettlingCourse extends StatelessWidget {
  const SettlingCourse({
    super.key,
    required this.from,
    required this.to,
    required this.velocity,
    required this.clock,
    required this.child,
  });

  // 120 ms before impact, up to 400 ms of travel, 80 ms up, 320 ms back.
  static const duration = Duration(milliseconds: 920);
  static final _position = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
    ratio: .58,
  );
  static final _scale = SpringSimulation(
    SpringDescription.withDampingRatio(mass: 1, stiffness: 1500, ratio: .7),
    0,
    1,
    0,
  );
  final Rect from, to;
  final Offset velocity;
  final Animation<double> clock;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delta = from.center - to.center;
    final x = SpringSimulation(_position, delta.dx, 0, velocity.dx);
    final y = SpringSimulation(_position, delta.dy, 0, velocity.dy);
    return Positioned.fromRect(
      rect: to,
      child: AnimatedBuilder(
        animation: clock,
        builder: (_, card) {
          final sec = clock.value / 1000;
          final scale = _scale.x(sec);
          return Transform.translate(
            offset: Offset(x.x(sec), y.x(sec)),
            child: Transform.scale(
              scaleX: 1 + (from.width / to.width - 1) * (1 - scale),
              scaleY: 1 + (from.height / to.height - 1) * (1 - scale),
              child: card,
            ),
          );
        },
        child: child,
      ),
    );
  }
}

/// The Android wave travels in physical pixels. The board supplies a single
/// clock to the moving card and all its neighbours only while settling.
class LandingRipple extends StatelessWidget {
  const LandingRipple({
    super.key,
    required this.clock,
    required this.distance,
    required this.child,
  });
  final Animation<double> clock;
  final double distance;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = 120 + ((distance - 90) * .3).clamp(0, 400);
    return AnimatedBuilder(
      animation: clock,
      child: child,
      builder: (_, card) {
        final time = clock.value - start;
        if (time <= 0 || time >= 400) return card!;
        const ease = Curves.fastOutSlowIn;
        final amount = time < 80
            ? ease.transform(time / 80)
            : 1 - ease.transform((time - 80) / 320);
        return Transform.scale(scale: 1 + .08 * amount, child: card);
      },
    );
  }
}

typedef WeekDrag = ({int origin, int direction});

/// This layer belongs to the week pane, even in a split tablet layout. It is
/// outside the scrolling grid so the hint stays still during a page turn.
class WeekDragHint extends StatelessWidget {
  const WeekDragHint({
    super.key,
    required this.status,
    required this.week,
    required this.bottom,
    required this.accent,
  });
  final ValueListenable<WeekDrag?> status;
  final int week;
  final double bottom;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fade = reduce ? Duration.zero : const Duration(milliseconds: 200);
    final exit = reduce ? Duration.zero : const Duration(milliseconds: 160);
    return IgnorePointer(
      child: ValueListenableBuilder(
        valueListenable: status,
        builder: (context, drag, _) {
          final direction = drag?.direction ?? 0;
          final left = direction < 0;
          return Stack(
            children: [
              if (direction != 0)
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: left ? 0 : null,
                  right: left ? null : 0,
                  width: 24,
                  child: DecoratedBox(
                    key: const ValueKey('drag-edge'),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: left
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        end: left
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        colors: [
                          accent.withValues(alpha: .34),
                          accent.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: Center(
                      child: NexioIcon(
                        left
                            ? NexioSymbol.chevronBackward
                            : NexioSymbol.chevronForward,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 8,
                right: 8,
                bottom: bottom,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: fade,
                    reverseDuration: exit,
                    child: drag == null
                        ? null
                        : SoftGlass(
                            key: const ValueKey('drag-week-hint'),
                            radius: 40,
                            trackPointer: false,
                            shadow: false,
                            material: context.glass,
                            tint: accent.withValues(
                              alpha: context.dark ? .62 : .72,
                            ),
                            child: resizeContent(
                              context,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 7,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: RichText(
                                    textScaler: MediaQuery.textScalerOf(
                                      context,
                                    ),
                                    text: TextSpan(
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        height: 1.2,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      children: [
                                        if (drag.origin != week)
                                          TextSpan(
                                            text:
                                                '${context.week(drag.origin)} → ',
                                            style: const TextStyle(
                                              color: Color(0xb8ffffff),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        TextSpan(text: context.week(week)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
