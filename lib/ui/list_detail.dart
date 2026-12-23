import 'dart:math' as math;
// Flutter OH still distributes the Cupertino route widgets in the SDK.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoPageTransition;
import 'adaptive.dart';
import 'kit.dart';
import 'page_morph.dart';

/// One panel tree for a phone, book fold or tablet. Both editors and list
/// positions survive changes of width without moving to another route.
class ListDetail extends StatelessWidget {
  const ListDetail({
    super.key,
    required this.list,
    required this.detail,
    required this.showDetail,
    required this.onClose,
    this.onCancel,
    this.detailKey,
    this.detailOrigin,
  });
  final Widget Function(bool wide) list, detail;
  final bool showDetail;
  final VoidCallback onClose;
  final VoidCallback? onCancel;
  final Key? detailKey;
  final Rect? detailOrigin;

  @override
  Widget build(BuildContext context) {
    final hinge = verticalHinge(context);
    return singlePanel(
      context,
      LayoutBuilder(
        builder: (c, box) {
          final wide = box.maxWidth >= 840 || hinge != null;
          final width = wide
              ? hinge?.left ?? (box.maxWidth * .38).clamp(320.0, 435.0)
              : box.maxWidth;
          final single = showDetail && !wide && onCancel == null;
          return PopScope(
            canPop: onCancel == null && !single,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) (onCancel ?? (single ? onClose : null))?.call();
            },
            child: _Panels(
              width: width,
              start: wide ? hinge?.right ?? width + 1 : 0,
              single: single,
              onClose: onClose,
              list: list(wide),
              detail: single || wide ? detail(wide) : null,
              detailKey: detailKey,
              detailOrigin: wide ? null : detailOrigin,
            ),
          );
        },
      ),
      enabled: hinge == null,
    );
  }
}

class _Panels extends StatefulWidget {
  const _Panels({
    required this.width,
    required this.start,
    required this.single,
    required this.onClose,
    required this.list,
    required this.detail,
    required this.detailKey,
    required this.detailOrigin,
  });
  final double width, start;
  final bool single;
  final VoidCallback onClose;
  final Widget list;
  final Widget? detail;
  final Key? detailKey;
  final Rect? detailOrigin;

  @override
  State<_Panels> createState() => _PanelsState();
}

class _PanelsState extends State<_Panels> with SingleTickerProviderStateMixin {
  // PopScope intercepts hardware back, so on iOS the outer route is no
  // longer responsible for the leading-edge gesture while a detail is open.
  late final position = AnimationController(vsync: this, value: 1);
  bool swiping = false;
  Key? switcherKey;

  @override
  void didUpdateWidget(_Panels old) {
    super.didUpdateWidget(old);
    // A committed swipe already moved the page off screen.
    if (swiping && widget.detail == null) switcherKey = UniqueKey();
    if (swiping &&
        (!widget.single ||
            widget.width != old.width ||
            widget.detail?.key != old.detail?.key)) {
      swiping = false;
      position.value = 1;
    }
  }

  @override
  void dispose() {
    position.dispose();
    super.dispose();
  }

  Future<void> settle(double velocity, {bool cancel = false}) async {
    if (!swiping || !widget.single) return;
    final back =
        !cancel && (velocity.abs() >= 1 ? velocity > 0 : position.value < .5);
    final target = back ? 0.0 : 1.0;
    final ms = MediaQuery.disableAnimationsOf(context)
        ? 0
        : (300 * (target - position.value).abs()).round();
    try {
      await position
          .animateTo(
            target,
            duration: Duration(milliseconds: ms),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted || !swiping) return;
    if (back) {
      widget.onClose();
    } else {
      setState(() => swiping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final single = widget.single;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final dir = Directionality.of(context) == TextDirection.ltr ? 1.0 : -1.0;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final morph = widget.detailOrigin != null;
    final animate = !reduce && !swiping;
    final duration = !animate
        ? Duration.zero
        : morph
        ? NexioMorphTransition.openDuration
        : const Duration(milliseconds: 210);
    final padding = MediaQuery.viewPaddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          width: widget.width,
          top: 0,
          bottom: 0,
          child: PageBackdrop(
            covered: single && !swiping,
            animate: animate && morph,
            child: TickerMode(
              enabled: !single,
              child: ExcludeFocus(
                excluding: single,
                child: ExcludeSemantics(
                  excluding: single,
                  child: IgnorePointer(ignoring: single, child: widget.list),
                ),
              ),
            ),
          ),
        ),
        if (widget.start == widget.width + 1)
          Positioned(
            left: widget.width,
            width: 1,
            top: 0,
            bottom: 0,
            child: VerticalDivider(width: 1, color: context.chip),
          ),
        Positioned(
          key: widget.detailKey,
          left: widget.start,
          top: 0,
          bottom: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: widget.detail == null || swiping,
            child: CupertinoPageTransition(
              primaryRouteAnimation: position,
              secondaryRouteAnimation: kAlwaysDismissedAnimation,
              linearTransition: true,
              child: AnimatedSwitcher(
                key: switcherKey,
                duration: duration,
                reverseDuration: animate && morph
                    ? pageReturnDuration
                    : duration,
                switchInCurve: morph ? Curves.linear : Curves.easeOutCubic,
                switchOutCurve: morph ? Curves.linear : Curves.easeInCubic,
                transitionBuilder: _transition,
                child: widget.detail,
              ),
            ),
          ),
        ),
        if (ios && single)
          PositionedDirectional(
            start: 0,
            top: 0,
            bottom: 0,
            width: math.max(20, dir > 0 ? padding.left : padding.right),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onHorizontalDragStart: (_) {
                position.stop();
                setState(() => swiping = true);
              },
              onHorizontalDragUpdate: (d) {
                if (swiping) position.value -= dir * d.delta.dx / widget.width;
              },
              onHorizontalDragCancel: () => settle(0, cancel: true),
              onHorizontalDragEnd: (d) =>
                  settle(dir * (d.primaryVelocity ?? 0) / widget.width),
            ),
          ),
      ],
    );
  }

  Widget _transition(Widget child, Animation<double> animation) {
    final origin = widget.detailOrigin;
    if (origin != null) {
      return pageMorph(
        anchor: origin,
        radius: 16,
        animation: animation,
        child: child,
      );
    }
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(.08, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }
}
