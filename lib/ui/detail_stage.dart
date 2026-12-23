part of 'details.dart';

/// The spread and the editor share a route and a note buffer. Only mount
/// editable fields after the user actually opens the list.
class _DetailStage extends StatefulWidget {
  const _DetailStage({
    required this.events,
    required this.drafts,
    required this.anchoredAt,
    required this.longPress,
  });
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
  late final List<Occurrence> _conflicts;
  final _cards = <Occurrence, GlobalKey>{};
  final _from = <Occurrence, Rect>{};
  bool _list = false, _moving = false;
  bool get _twoPages => _conflicts.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final active = widget.events
        .where((e) => !e.inactive && !e.cancelled)
        .toList();
    final overlap = active
        .where(
          (e) => active.any(
            (other) => other != e && other.span.intersects(e.span),
          ),
        )
        .toList();
    _conflicts = widget.longPress || !overlap.contains(widget.events.first)
        ? []
        : overlap.reversed.toList();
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
    final route = ModalRoute.of(context)!.animation!;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final bottom = math.max(56.0, media.viewPadding.bottom + 8);
    final buttons =
        media.size.height - keyboard - media.viewPadding.top - bottom > 148 &&
        keyboard == 0;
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
                bottom: bottom,
                child: Center(
                  child: _DetailControls(
                    animation: _swap,
                    hasSpread: _twoPages,
                    list: _list,
                    onBack: () => _switch(false),
                    onTap: () => _list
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
        : route.drive(
            CurveTween(
              curve: const Interval(.12, .42, curve: Curves.easeInOut),
            ),
          );
    Widget tile(int index) {
      final item = widget.events[index];
      final tint =
          systemCourseColors(context, item.course)?.tint ??
          item.tintOf(context);
      final surface = Color.alphaBlend(
        tint.withValues(alpha: context.dark ? .24 : .13),
        context.card,
      );
      final card = RepaintBoundary(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: _DetailCard(
            event: item,
            reveal: reveal,
            tint: tint,
            surface: surface,
            notes: widget.drafts[item],
            onAction: (action) => _act(item, action),
            showActions: widget.longPress,
          ),
        ),
      );
      return NexioMorphTransition(
        anchor: widget.anchoredAt,
        containColor: surface,
        animation: route,
        index: index,
        count: widget.events.length,
        child: fromSpread
            ? NexioMorphTransition(
                animation: _swap,
                anchor: _from[item] ?? widget.anchoredAt,
                preEased: true,
                containColor: surface,
                sourceRadius: 16,
                child: card,
              )
            : card,
      );
    }

    return AnimatedPadding(
      duration: media.disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(
        pad.left + 16,
        pad.top + 8,
        pad.right + 16,
        keyboard + bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            physics: bounce,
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
    final primary = SoftGlass(
      material: context.glass,
      radius: 28,
      child: _button(
        context,
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 155),
          child: NexioIcon(
            list ? NexioSymbol.add : NexioSymbol.more,
            key: ValueKey(list),
            size: 26,
            color: context.ink,
          ),
        ),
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
                child: _button(
                  context,
                  NexioIcon(
                    NexioSymbol.chevronBackward,
                    color: context.ink,
                    size: 25,
                  ),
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
