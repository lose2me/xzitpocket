part of '../onboarding.dart';

const _sky = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xffe3efff), Color(0xfff9fcff)],
  ),
);

/// Keep language, scroll position and the completed globe animation while
/// the selected card expands into the setup flow.
class _SetupReveal extends StatefulWidget {
  const _SetupReveal({
    required this.open,
    required this.selection,
    required this.next,
    required this.activation,
    required this.child,
  });
  final bool open;
  final GlobalKey selection, next;
  final Widget activation, child;

  @override
  State<_SetupReveal> createState() => _SetupRevealState();
}

class _SetupRevealState extends State<_SetupReveal>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: NexioMorphTransition.openDuration,
    reverseDuration: pageReturnDuration,
    value: widget.open ? 1 : 0,
  );
  bool _reduce = false;
  Rect? _source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _progress.value = widget.open ? 1 : 0;
  }

  @override
  void didUpdateWidget(_SetupReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    if (_reduce) {
      _progress.value = widget.open ? 1 : 0;
      return;
    }
    final card = entryAnchor(widget.selection.currentContext);
    final next = entryAnchor(widget.next.currentContext);
    _source =
        card != null &&
            card.bottom > 0 &&
            (next == null || card.center.dy < next.top)
        ? card
        : next;
    if (widget.open) {
      _progress.forward();
    } else {
      _progress.reverse();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activation = RepaintBoundary(
      child: DecoratedBox(decoration: _sky, child: widget.activation),
    );
    final sheet = NexioMorphTransition(
      key: const ValueKey('setup-morph'),
      animation: _progress,
      anchor: _source,
      sourceRadius: 22,
      targetRadius: 0,
      child: ColoredBox(
        color: Colors.white,
        child: FadeTransition(
          opacity: _progress.drive(
            CurveTween(curve: const Interval(0, .28, curve: Curves.easeOut)),
          ),
          child: RepaintBoundary(
            child: DecoratedBox(decoration: _sky, child: widget.child),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_progress.value);
        return Stack(
          fit: StackFit.expand,
          children: [
            PageBackdrop.frame(
              t,
              IgnorePointer(
                ignoring: widget.open,
                child: TickerMode(
                  enabled: !_progress.isCompleted,
                  child: activation,
                ),
              ),
              hidden: _progress.isCompleted,
            ),
            if (!_progress.isDismissed) ...[
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: .18 * t),
                ),
              ),
              IgnorePointer(ignoring: !widget.open, child: sheet),
            ],
          ],
        );
      },
    );
  }
}

class _StepSwitch extends StatelessWidget {
  const _StepSwitch({required this.child, this.title = false});
  final Widget child;
  final bool title;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : title
        ? const Duration(milliseconds: 280)
        : PaneFade.duration,
    switchInCurve: Curves.fastOutSlowIn,
    switchOutCurve: Curves.fastOutSlowIn.flipped,
    transitionBuilder: (content, animation) => AnimatedBuilder(
      animation: animation,
      child: RepaintBoundary(child: content),
      builder: (context, page) => IgnorePointer(
        ignoring: animation.status == AnimationStatus.reverse,
        child: PaneFade(
          animation.value,
          shrink: title ? .05 : .02,
          child: page!,
        ),
      ),
    ),
    child: child,
  );
}
