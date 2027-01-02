import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/physics.dart';

import 'kit.dart';
import 'page_morph.dart';

/// One clock drives both the selection pill and the visible pages. An
/// interrupted switch continues from its current position without a jump.
class HomeMotion extends StatefulWidget {
  const HomeMotion({
    super.key,
    required this.tab,
    required this.wide,
    required this.settingsOpen,
    required this.builder,
    required this.width,
    this.onSwipe,
  });

  final int tab;
  final bool wide, settingsOpen;
  final double width;
  final ValueChanged<int>? onSwipe;
  final Widget Function(
    Animation<double> position,
    Animation<double>? reveal,
    Widget Function(Widget) wrapHeader,
  )
  builder;

  @override
  State<HomeMotion> createState() => _HomeMotionState();
}

class _HomeMotionState extends State<HomeMotion> with TickerProviderStateMixin {
  late final position = AnimationController(
    value: widget.tab.toDouble(),
    vsync: this,
    debugLabel: 'Home tab',
  );
  bool reduce = false;

  // Settings is a third tab on tablets, never an intermediate stop during
  // a Today/Week swipe. Keep its clock independent and allocate it on demand.
  AnimationController? reveal;

  void _settings() {
    if (reveal == null && !widget.settingsOpen) return;
    final controller = reveal ??= AnimationController(
      vsync: this,
      duration: PaneFade.duration,
      debugLabel: 'Tablet settings',
    );
    if (reduce) {
      controller.value = widget.settingsOpen ? 1 : 0;
    } else if (widget.settingsOpen) {
      controller.animateTo(1, curve: Curves.fastOutSlowIn);
    } else {
      controller.animateBack(0, curve: Curves.fastOutSlowIn).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) position.value = widget.tab.toDouble();
    if (reduce || widget.settingsOpen && reveal == null) _settings();
  }

  double? startX;
  double startPage = 0, dragPage = 0;
  int? settling;

  @override
  void didUpdateWidget(HomeMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settingsOpen != oldWidget.settingsOpen) _settings();
    final target = widget.tab.toDouble();
    if (widget.wide != oldWidget.wide ||
        reduce ||
        startX != null &&
            (widget.width != oldWidget.width || widget.onSwipe == null)) {
      position.value = target;
      if (widget.tab != oldWidget.tab ||
          widget.width != oldWidget.width ||
          widget.wide ||
          widget.onSwipe == null) {
        startX = null;
      }
      settling = null;
    } else if (widget.tab != oldWidget.tab) {
      startX = null;
      if (settling == widget.tab) {
        settling = null;
      } else if (widget.wide) {
        position.animateTo(
          target,
          duration: PaneFade.duration,
          curve: Curves.fastOutSlowIn,
        );
      } else {
        _settle(target, stiffness: 320);
      }
    }
  }

  void _settle(
    double target, {
    required double stiffness,
    double velocity = 0,
  }) {
    if (reduce || position.value == target) {
      position.value = target;
      return;
    }
    position.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: stiffness),
        position.value,
        target,
        velocity,
        tolerance: const Tolerance(distance: .00005, velocity: .001),
        snapToEnd: true,
      ),
    );
  }

  // Match PageSwitchState. Track global coordinates because the header
  // moves under the finger, and normalize against the entire pane width.
  void _release(DragEndDetails? details) {
    if (startX == null || !mounted) return;
    startX = null;
    final speed = -(details?.primaryVelocity ?? 0) / widget.width;
    final target = details == null
        ? widget.tab
        : (dragPage + speed * .35).round().clamp(0, 1);
    final limit = (target - dragPage).abs() * 3.2;
    _settle(
      target.toDouble(),
      stiffness: 300,
      velocity: speed.clamp(-limit, limit),
    );
    if (target != widget.tab) {
      settling = target;
      widget.onSwipe?.call(target);
    }
  }

  Widget wrapHeader(Widget header) {
    if (widget.wide || widget.width <= 0 || widget.onSwipe == null) {
      // The timetable scrolls behind the gaps between the date labels.
      return Listener(behavior: HitTestBehavior.opaque, child: header);
    }
    // Once the horizontal recognizer has won the arena, an OS interruption
    // can arrive as a zero-velocity drag end. Restore the page first.
    return Listener(
      onPointerCancel: (_) => _release(null),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (d) {
          position.stop();
          settling = null;
          startPage = dragPage = position.value;
          startX = d.globalPosition.dx;
        },
        onHorizontalDragUpdate: (d) {
          final x = startX;
          if (x == null) return;
          dragPage = (startPage + (x - d.globalPosition.dx) / widget.width)
              .clamp(0.0, 1.0);
          if (!reduce) position.value = dragPage;
        },
        onHorizontalDragEnd: _release,
        onHorizontalDragCancel: () => _release(null),
        child: header,
      ),
    );
  }

  @override
  void dispose() {
    reveal?.dispose();
    position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    position.view,
    widget.settingsOpen || (reveal?.value ?? 0) > 0 ? reveal!.view : null,
    wrapHeader,
  );
}

/// A mounted but hidden page keeps its vertical scroll and selected week.
/// The page tree is never rebuilt on animation ticks.
class HomePane extends StatefulWidget {
  const HomePane({
    super.key,
    required this.page,
    required this.active,
    required this.reveal,
    required this.settingsOpen,
    required this.position,
    required this.wide,
    required this.split,
    required this.child,
  });

  final int page, active;
  final Animation<double> position;
  final bool wide, split, settingsOpen;
  final Animation<double>? reveal;
  final Widget child;

  @override
  State<HomePane> createState() => _HomePaneState();
}

class _HomePaneState extends State<HomePane> {
  late bool _ready = widget.split || widget.active == widget.page;

  @override
  void initState() {
    super.initState();
    // A post-frame callback can still run while the GPU draws the timetable.
    // Wait for rasterization before laying out the hidden tab.
    if (!_ready) {
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
        if (mounted && !_ready) setState(() => _ready = true);
      });
    }
  }

  @override
  void didUpdateWidget(HomePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ready |= widget.split || widget.active == widget.page;
  }

  @override
  Widget build(BuildContext context) {
    final HomePane(:page, :active, :split, :wide, :position, :child) = widget;
    final enabled = !widget.settingsOpen && (active == page || split);
    if (!_ready) return const SizedBox.expand();
    return AnimatedBuilder(
      animation: widget.reveal == null
          ? position
          : Listenable.merge([position, widget.reveal]),
      child: ExcludeFocus(
        excluding: !enabled,
        child: ExcludeSemantics(
          excluding: !enabled,
          child: IgnorePointer(
            ignoring: !enabled,
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
      builder: (context, child) {
        final offset = page - position.value;
        final visibility = 1.0 - offset.abs();
        final cover = widget.reveal?.value ?? 0;
        final hidden = cover == 1 || !split && visibility == 0;
        Widget view;
        if (wide) {
          view = PaneFade(
            (split ? 1.0 : visibility) * (1 - cover),
            child: split
                ? Transform.scale(scale: .98 + .02 * visibility, child: child)
                : child!,
          );
        } else {
          view = FractionalTranslation(
            translation: Offset(offset, 0),
            child: child,
          );
        }
        return Offstage(
          offstage: hidden,
          child: TickerMode(enabled: !hidden, child: view),
        );
      },
    );
  }
}

/// The return action sits 12 dp above the two-tab capsule. Its center is
/// offset from the capsule by half the space reserved for settings.
class ReturnToNow extends StatelessWidget {
  const ReturnToNow({
    super.key,
    required this.visible,
    required this.week,
    required this.accent,
    required this.navWidth,
    required this.onTap,
  });
  final bool visible, week;
  final Color accent;
  final double? navWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = context.tr('今');
    final label = context.tr(week ? '回到本周' : '回到今天');
    final textSize = MediaQuery.textScalerOf(
      context,
    ).scale(20).clamp(18.0, 30.0);
    const lineHeight = 1.45;
    final size = Size(
      56 + (badge.length > 1 ? 2.2 : 1.0) * textSize,
      16 + lineHeight * textSize,
    );
    final bar = navWidth;
    final shift = Directionality.of(context) == TextDirection.rtl
        ? 33.0
        : -33.0;
    return GlassBud(
      size: size,
      visible: visible,
      material: context.glass,
      accent: accent,
      neighbor: bar == null
          ? null
          : Rect.fromLTWH(
              size.width / 2 - bar + shift,
              size.height + 12,
              2 * bar,
              56,
            ),
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: NexioPress(
          label: label,
          onTap: onTap,
          child: ExcludeSemantics(
            child: Center(
              child: Text(
                badge,
                textScaler: TextScaler.noScaling,
                maxLines: 1,
                style: TextStyle(
                  fontSize: textSize,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  height: lineHeight,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
