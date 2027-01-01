import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/physics.dart';
import 'app_context.dart';

class _CardRoute<T> extends RawDialogRoute<T> {
  _CardRoute({
    required this.expand,
    required super.pageBuilder,
    required super.transitionBuilder,
    required super.transitionDuration,
    required super.barrierColor,
    required super.barrierLabel,
    required super.anchorPoint,
  });

  final bool expand;

  @override
  Duration get reverseTransitionDuration => expand
      ? NexioCardMotion.returnDuration(transitionDuration)
      : transitionDuration;
}

Future<T?> showCardOverlay<T>(
  BuildContext context,
  WidgetBuilder builder, {
  ValueChanged<RawDialogRoute<T>>? onPushed,
  bool nested = false,
  bool blurBackground = false,
  ValueChanged<NexioCardMotion>? onExpand,
  Offset? anchorPoint,
  Duration duration = const Duration(milliseconds: 380),
}) {
  final backdrop = onExpand == null
      ? null
      : NexioMorphBackdrop.maybeOf(context);
  final blur = blurBackground || (onExpand != null && backdrop == null);
  late final Animation<double> opacity;
  final route = _CardRoute<T>(
    expand: onExpand != null,
    anchorPoint: anchorPoint,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: backdrop != null
        ? Colors.transparent
        : blur
        ? (context.dark ? const Color(0x992c2c2c) : const Color(0x52000000))
        : nested
        ? Colors.black.withValues(alpha: .20)
        : context.dark
        ? Colors.black.withValues(alpha: .36)
        : Colors.black.withValues(alpha: .18),
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : duration,
    transitionBuilder: (_, _, _, child) {
      if (!blur) return child;
      final sigma = 6 * opacity.value;
      return BackdropFilter(
        enabled: sigma > 0,
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: child,
      );
    },
    // RawDialogRoute places this below DisplayFeatureSubScreen. Flutter
    // adjusts safe insets there, but MediaQuery.size can still be the entire
    // window. Use the actual constrained size for the dialog and its children.
    pageBuilder: (_, _, _) => FadeTransition(
      opacity: opacity,
      child: LayoutBuilder(
        builder: (panel, constraints) {
          final media = MediaQuery.of(panel);
          return MediaQuery(
            data: media.copyWith(size: constraints.biggest),
            child: Material(
              type: MaterialType.transparency,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pop(panel),
                    child: const SizedBox.expand(),
                  ),
                  Builder(builder: builder),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
  final result = Navigator.of(context, rootNavigator: true).push(route);
  if (onExpand != null) {
    final motion = NexioCardMotion(route);
    opacity = motion.overlayOpacity;
    backdrop?.followCard(motion);
    onExpand(motion);
  } else {
    opacity = route.animation!.drive(CurveTween(curve: Curves.easeOutCubic));
  }
  onPushed?.call(route);
  return result;
}

/// The route supplies the dimmed backdrop. This inner panel stays within
/// the available window and follows changes to the on-screen keyboard.
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.tint,
    this.anchor,
    this.radius = 40,
    this.maxWidth = 444,
    this.alignment = Alignment.center,
  });
  const GlassDialog.bottom({Key? key, required Widget child})
    : this(
        key: key,
        alignment: Alignment.bottomCenter,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
        maxWidth: 420,
        radius: 42,
        child: child,
      );

  final Widget child;
  final EdgeInsets margin;
  final Color? tint;
  final Rect? anchor;
  final double radius, maxWidth;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context);
    final size = MediaQuery.sizeOf(context);
    final large = size.width >= 840 && size.height >= 480;
    final expandedSheet = large && alignment == Alignment.bottomCenter;
    final placement = expandedSheet ? Alignment.center : alignment;
    final bottom = placement == Alignment.bottomCenter;
    // Compact panels keep a navigation-bar gap above the IME. SafeArea
    // already supplies it while the keyboard is hidden.
    final outside = bottom
        ? margin.copyWith(
            bottom:
                math.max(
                  22.0,
                  MediaQuery.viewPaddingOf(context).bottom + margin.bottom,
                ) -
                safe.bottom,
          )
        : margin;
    final surface = SoftGlass(
      backdropGroupKey: BackdropGroup.of(context)?.backdropKey,
      radius: radius,
      material: context.glass,
      tint: tint ?? context.card.withValues(alpha: context.dark ? .80 : .72),
      shadow: false,
      child: child,
    );
    final animation = ModalRoute.of(context)!.animation!;
    return SafeArea(
      minimum: placement == Alignment.center && keyboard.bottom == 0
          ? EdgeInsets.symmetric(vertical: math.max(safe.top, safe.bottom))
          : EdgeInsets.zero,
      child: AnimatedPadding(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: keyboard + outside,
        curve: Curves.easeOut,
        child: Align(
          alignment: placement,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: expandedSheet ? size.height * 2 / 3 : double.infinity,
            ),
            child: anchor == null
                ? PanelMotion(
                    animation: animation,
                    bottom: bottom,
                    child: surface,
                  )
                : NexioMorphTransition(
                    anchor: anchor,
                    sourceRadius: 20,
                    targetRadius: radius,
                    animation: animation,
                    child: surface,
                  ),
          ),
        ),
      ),
    );
  }
}

/// The compact sheet travels from the bottom. A centered panel grows from
/// 80 percent. Only the paint transform changes while the route animates.
class PanelMotion extends StatelessWidget {
  const PanelMotion({
    super.key,
    required this.animation,
    required this.bottom,
    required this.child,
  });
  final Animation<double> animation;
  final bool bottom;
  final Widget child;

  static final _compact = _PanelSpring(450, .88);
  static final _large = _PanelSpring(380, .9);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final progress = animation.drive(
      CurveTween(curve: bottom ? _compact : _large),
    );
    if (!bottom) {
      return ScaleTransition(
        scale: progress.drive(Tween(begin: .8, end: 1.0)),
        child: child,
      );
    }
    return SlideTransition(
      position: progress.drive(
        Tween(begin: const Offset(0, 1.05), end: Offset.zero),
      ),
      child: child,
    );
  }
}

class _PanelSpring extends Curve {
  _PanelSpring(double stiffness, double ratio)
    : motion = SpringSimulation(
        SpringDescription.withDampingRatio(
          mass: 1,
          stiffness: stiffness,
          ratio: ratio,
        ),
        0,
        1,
        0,
      );
  final SpringSimulation motion;

  @override
  double transformInternal(double t) => motion.x(t * .38);
}
