import 'dart:math' as math;
import 'adaptive.dart';
import 'kit.dart';
import 'page_morph.dart';
import 'window_corners.dart';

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
    this.onNestedBack,
    this.onExit,
    this.railInset,
    this.detailKey,
    this.detailOrigin,
  });
  final Widget Function(bool wide) list, detail;
  final bool showDetail;
  final VoidCallback onClose;
  final VoidCallback? onCancel;

  /// A subpage owns Back, including the iOS leading-edge gesture.
  final VoidCallback? onNestedBack, onExit;
  final double? railInset;
  final Key? detailKey;
  final Rect? detailOrigin;

  @override
  Widget build(BuildContext context) {
    final hinge = verticalHinge(context)?.shift(Offset(-(railInset ?? 0), 0));
    return singlePanel(
      context,
      LayoutBuilder(
        builder: (c, box) {
          // The main rail already consumes part of a tablet window. Keep
          // space for both the search input and an editable detail column.
          final preferred = railInset == null
              ? null
              : MediaQuery.sizeOf(context).width * .39;
          final wide =
              box.maxWidth >= (preferred == null ? 840 : 640) || hinge != null;
          final width = !wide
              ? box.maxWidth
              : hinge?.left ??
                    preferred?.clamp(300.0, box.maxWidth - 340) ??
                    (box.maxWidth * .38).clamp(320.0, 435.0);
          final single = showDetail && !wide && onCancel == null;
          final handleBack =
              onNestedBack ?? onCancel ?? (single ? onClose : onExit);
          return PopScope(
            canPop: handleBack == null,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) handleBack?.call();
            },
            child: _Panels(
              width: width,
              start: wide ? hinge?.right ?? width + 1 : 0,
              single: single,
              nested: onNestedBack != null,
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
    required this.nested,
    required this.onClose,
    required this.list,
    required this.detail,
    required this.detailKey,
    required this.detailOrigin,
  });
  final double width, start;
  final bool single, nested;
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
  bool get slide => widget.start == 0 && widget.detailOrigin == null;
  late final position = AnimationController(
    vsync: this,
    value: slide && !widget.single ? 0 : 1,
  );
  Widget? closing;
  bool swiping = false;
  Key? switcherKey;

  @override
  void didUpdateWidget(_Panels old) {
    super.didUpdateWidget(old);
    final resized = old.width != widget.width || old.start != widget.start;
    final committed = swiping && widget.detail == null;
    if (committed) switcherKey = UniqueKey();
    if (resized || committed || widget.detail?.key != old.detail?.key) {
      swiping = false;
    }

    if (resized ||
        committed ||
        !slide ||
        MediaQuery.disableAnimationsOf(context)) {
      closing = null;
      if (!swiping) position.value = slide && !widget.single ? 0 : 1;
    } else if (widget.single != old.single) {
      if (widget.single) {
        closing = null;
        NexioPageSlide.settle(position, open: true);
      } else {
        // Keep the same page mounted until the last frame of the return.
        closing = old.detail;
        NexioPageSlide.settle(position, open: false).then((_) {
          if (mounted) setState(() => closing = null);
        });
      }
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
    try {
      await NexioPageSlide.settle(
        position,
        open: !back,
        reduced: MediaQuery.disableAnimationsOf(context),
      ).orCancel;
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
    final duration = !animate || slide
        ? Duration.zero
        : morph
        ? NexioMorphTransition.openDuration
        : const Duration(milliseconds: 210);
    final padding = MediaQuery.viewPaddingOf(context);
    final panels = Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          width: widget.width,
          top: 0,
          bottom: 0,
          child: NexioPageSlide.behind(
            progress: slide || swiping ? position : kAlwaysDismissedAnimation,
            child: PageBackdrop(
              covered: single && !swiping && morph,
              animate: animate && morph,
              child: TickerMode(
                enabled: !single,
                child: ExcludeFocus(
                  excluding: single,
                  child: ExcludeSemantics(
                    excluding: single,
                    child: IgnorePointer(
                      ignoring: single || closing != null,
                      child: widget.list,
                    ),
                  ),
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
            child: NexioPageSlide(
              progress: position,
              corners: WindowCorners.of(context),
              child: RepaintBoundary(
                child: AnimatedSwitcher(
                  key: switcherKey,
                  duration: duration,
                  reverseDuration: animate && morph
                      ? pageReturnDuration
                      : duration,
                  switchInCurve: morph ? Curves.linear : Curves.easeOutCubic,
                  switchOutCurve: morph ? Curves.linear : Curves.easeInCubic,
                  transitionBuilder: _transition,
                  child: widget.detail ?? closing,
                ),
              ),
            ),
          ),
        ),
        if (ios && single && !widget.nested)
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
    return GlassMotion(motion: position, child: panels);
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
