part of 'details.dart';

/// The spread and the editor share a route and a note buffer. Only mount
/// editable fields after the user actually opens the list.
class _DetailStage extends StatefulWidget {
  const _DetailStage({
    required this.flight,
    required this.events,
    required this.drafts,
    required this.anchoredAt,
    required this.longPress,
  });
  final Animation<double> flight;
  final List<Occurrence> events;
  final Map<Occurrence, _Notes> drafts;
  final Rect? anchoredAt;
  final bool longPress;
  @override
  State<_DetailStage> createState() => _DetailStageState();
}

class _DetailStageState extends State<_DetailStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _swap;
  late final CardGroup _group;
  late final List<Occurrence> _conflicts;
  final _cards = <Occurrence, GlobalKey>{};
  final _from = <Occurrence, Rect>{};
  bool _list = false, _moving = false;
  bool get _twoPages => _conflicts.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _group = CardGroup(widget.events);
    _conflicts =
        widget.longPress || !_group.thisWeek.contains(widget.events.first)
        ? []
        : _group.thisWeek;
    for (final event in _conflicts) {
      _cards[event] = GlobalKey();
    }
    _list = !_twoPages;
    _swap = AnimationController(vsync: this, value: _list ? 1 : 0);
  }

  @override
  void dispose() {
    _swap.dispose();
    super.dispose();
  }

  void _measureSources() {
    _from.clear();
    for (final entry in _cards.entries) {
      final rect = entryAnchor(entry.value.currentContext);
      if (rect != null) _from[entry.key] = rect;
    }
  }

  void _switch(bool list) {
    if (!_twoPages || list == _list) return;
    if (!_moving) _measureSources();
    FocusScope.of(context).unfocus();
    final instant = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _list = list;
      _moving = !instant;
    });
    final target = list ? 1.0 : 0.0;
    if (instant) {
      _swap.value = target;
      return;
    }
    _swap
        .animateWith(
          SpringSimulation(
            SpringDescription.withDampingRatio(
              mass: 1,
              stiffness: 220,
              ratio: .78,
            ),
            _swap.value,
            target,
            _swap.velocity,
            tolerance: const Tolerance(distance: .0025, velocity: .01),
          ),
        )
        .then((_) {
          if (mounted && _list == list) {
            _swap.value = target;
            setState(() => _moving = false);
          }
        });
  }

  void _act(Occurrence event, EntryAction action) =>
      Navigator.of(context).pop<EntryChoice>((event: event, action: action));

  @override
  Widget build(BuildContext context) {
    final route = widget.flight;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final bottom = math.max(56.0, media.viewPadding.bottom + 8);
    final buttons =
        media.size.height - keyboard - media.viewPadding.top - bottom > 148;
    return PopScope<EntryChoice>(
      canPop: !_list || !_twoPages,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) _switch(false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => Navigator.pop(context),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_twoPages)
              IgnorePointer(
                ignoring: _list,
                child: ExcludeSemantics(
                  excluding: _list,
                  child: FadeTransition(
                    opacity: _swap
                        .drive(CurveTween(curve: const Interval(.04, .48)))
                        .drive(Tween(begin: 1.0, end: 0.0)),
                    child: _Spread(
                      entries: _conflicts,
                      cards: _cards,
                      anchor: widget.anchoredAt,
                      route: route,
                      bottom: buttons ? bottom + 68 : media.padding.bottom + 12,
                      onOpen: () => _switch(true),
                    ),
                  ),
                ),
              ),
            if (_list || _moving)
              IgnorePointer(
                ignoring: !_list,
                child: FadeTransition(
                  opacity: _swap.drive(
                    CurveTween(curve: const Interval(.02, .36)),
                  ),
                  child: _editors(
                    context,
                    route,
                    buttons ? bottom + 68 : media.padding.bottom + 6,
                  ),
                ),
              ),
            if (buttons)
              Positioned(
                left: 0,
                right: 0,
                bottom: bottom + keyboard,
                child: Center(
                  child: _DetailControls(
                    animation: _swap,
                    hasSpread: _twoPages,
                    list: _list,
                    onBack: () => _switch(false),
                    onTap: () => _swap.value >= .5
                        ? _act(widget.events.first, EntryAction.add)
                        : _switch(true),
                  ),
                ),
              )
            else if (!_list)
              Positioned(
                right: 16 + media.padding.right,
                bottom: media.padding.bottom + 8,
                child: PageAction(NexioSymbol.more, '更多', () => _switch(true)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _editors(
    BuildContext context,
    Animation<double> route,
    double bottom,
  ) {
    final media = MediaQuery.of(context);
    final pad = media.padding;
    final keyboard = media.viewInsets.bottom;
    final fromSpread = _twoPages;
    final reveal = fromSpread
        ? _swap.drive(
            CurveTween(
              curve: const Interval(.44, .87, curve: Curves.easeInOut),
            ),
          )
        : const AlwaysStoppedAnimation(1.0);
    final style = visibleScheduleStyle(context, context.model.style);
    Widget tile(int index) {
      final item = _group.ordered[index];
      final paint = ScheduleCardPaint.expanded(context, item, style);
      final card = RepaintBoundary(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: _DetailCard(
            event: item,
            conflict: _group.semesterConflicts.contains(item),
            reveal: reveal,
            style: style,
            paint: paint,
            notes: widget.drafts[item],
            onAction: (action) => _act(item, action),
            showActions: widget.longPress,
          ),
        ),
      );
      return NexioMorphTransition(
        anchor: widget.anchoredAt,
        containColor: paint.surface,
        animation: route,
        index: index,
        count: widget.events.length,
        child: fromSpread
            ? NexioMorphTransition(
                animation: _swap,
                anchor: _from[item] ?? widget.anchoredAt,
                preEased: true,
                containColor: paint.surface,
                sourceRadius: 16,
                child: card,
              )
            : card,
      );
    }

    // ExpandOverlay centers an 80 dp top spacer and 140 dp bottom spacer
    // with the cards. Release the extra space when the keyboard opens.
    final top = keyboard == 0 ? math.max(pad.top, bottom + 4 - 60) : pad.top;
    return AnimatedPadding(
      duration: media.disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(
        pad.left + 16,
        top,
        pad.right + 16,
        keyboard + bottom + 4,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 528),
          child: SingleChildScrollView(
            physics: bounce,
            padding: const EdgeInsets.symmetric(vertical: 3),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.events.length; i++) ...[
                  if (i > 0) gap,
                  tile(i),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailControls extends StatelessWidget {
  const _DetailControls({
    required this.animation,
    required this.hasSpread,
    required this.list,
    required this.onBack,
    required this.onTap,
  });
  final Animation<double> animation;
  final bool hasSpread, list;
  final VoidCallback onTap, onBack;

  Widget _button(
    BuildContext c,
    Widget icon,
    String title,
    VoidCallback callback,
  ) => Tooltip(
    message: c.tr(title),
    child: NexioPress(
      label: c.tr(title),
      onTap: callback,
      scale: .92,
      child: SizedBox.square(dimension: 56, child: Center(child: icon)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ink = context.ink.withValues(alpha: .8);
    // This pair sits over the dimmed page, not the live navigation bar.
    final surface = context.glass == GlassMaterial.solid
        ? null
        : context.dark
        ? context.card.withValues(alpha: .84)
        : const Color(0xfffafafa).withValues(alpha: .76);
    final add = NexioIcon(NexioSymbol.add, size: 26, color: ink);
    final crossfade = animation.drive(
      CurveTween(curve: const Interval(.38, .62)),
    );
    final primary = SoftGlass(
      material: context.glass,
      control: GlassControl.button,
      tint: surface,
      radius: 28,
      child: _button(
        context,
        hasSpread
            ? RotationTransition(
                turns: animation.drive(Tween(begin: 0.0, end: .25)),
                child: Stack(
                  children: [
                    FadeTransition(
                      opacity: ReverseAnimation(crossfade),
                      child: NexioIcon(NexioSymbol.more, size: 26, color: ink),
                    ),
                    FadeTransition(opacity: crossfade, child: add),
                  ],
                ),
              )
            : add,
        list ? '添加' : '更多',
        onTap,
      ),
    );
    if (!hasSpread) return primary;
    return AnimatedBuilder(
      animation: animation,
      child: SizedBox(
        width: 124,
        height: 56,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: GlassBud(
                visible: list,
                size: const Size.square(56),
                source: AxisDirection.right,
                neighbor: const Rect.fromLTWH(68, 0, 56, 56),
                material: context.glass,
                control: GlassControl.button,
                baseTint: surface,
                child: _button(
                  context,
                  NexioIcon(NexioSymbol.chevronBackward, color: ink, size: 26),
                  '返回',
                  onBack,
                ),
              ),
            ),
            Positioned(right: 0, top: 0, child: primary),
          ],
        ),
      ),
      builder: (c, child) => Transform.translate(
        offset: Offset(-34 * (1 - animation.value), 0),
        child: child,
      ),
    );
  }
}
