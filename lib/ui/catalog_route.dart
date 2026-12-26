import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'catalog.dart';
import 'kit.dart';
import 'page_morph.dart';

/// The home page folds into the active schedule. The catalogue stays still.
class CatalogRoute extends HomeRoute<void> {
  CatalogRoute._(this.home, this.card, {required super.animate})
    : super(
        builder: (_) => CatalogPage(activeCard: card),
        enter: const Duration(milliseconds: 320),
        exit: const Duration(milliseconds: 540),
      );

  static void open(BuildContext context) {
    final route = ModalRoute.of(context)!;
    if (!route.isCurrent) return;
    Navigator.of(context).push(
      CatalogRoute._(
        route,
        GlobalKey(),
        animate: !MediaQuery.disableAnimationsOf(context),
      ),
    );
  }

  final ModalRoute<dynamic> home;
  final GlobalKey card;

  @override
  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  ) => _CatalogMotion(home: home, card: card, motion: motion, child: child);
}

class _CatalogMotion extends StatefulWidget {
  const _CatalogMotion({
    required this.home,
    required this.card,
    required this.motion,
    required this.child,
  });
  final ModalRoute<dynamic> home;
  final GlobalKey card;
  final Animation<double> motion;
  final Widget child;

  @override
  State<_CatalogMotion> createState() => _CatalogMotionState();
}

class _CatalogMotionState extends State<_CatalogMotion> {
  _CatalogScene? scene;
  double turn = 1;
  double start = 0;

  @override
  void initState() {
    super.initState();
    bind();
  }

  void bind() {
    widget.motion.addStatusListener(status);
    status(widget.motion.status);
  }

  @override
  void didUpdateWidget(_CatalogMotion old) {
    super.didUpdateWidget(old);
    if (old.motion != widget.motion) {
      old.motion.removeStatusListener(status);
      bind();
    }
  }

  @override
  void dispose() {
    widget.motion.removeStatusListener(status);
    scene?.dispose();
    super.dispose();
  }

  double get progress {
    final a = widget.motion;
    if (a.status != AnimationStatus.reverse) {
      final t = 1 - a.value;
      return t * t * t;
    }
    return 1 - (1 - start) * math.pow(a.value / turn, 4.5);
  }

  void status(AnimationStatus state) {
    if (!state.isAnimating) {
      scene?.dispose();
      scene = null;
      return;
    }
    if (state == AnimationStatus.reverse) {
      turn = widget.motion.value;
      start = math.pow(1 - turn, 3).toDouble();
    }
    if (scene != null) return;
    final binding = WidgetsBinding.instance;
    // The navigator brings an offstage route on screen in a post-frame
    // callback. Both layouts are already available at that point.
    if (binding.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      capture();
    } else {
      binding.addPostFrameCallback((_) => capture());
    }
  }

  // Wait for the first list layout, or the newly selected timetable on pop.
  // The route boundary already contains the complete rendered home page.
  void capture() {
    if (!mounted || !widget.motion.status.isAnimating || scene != null) return;
    final home = widget.home.subtreeContext?.findRenderObject();
    final anchor = widget.card.currentContext;
    final card = entryAnchor(anchor);
    final frame = entryAnchor(context)!;
    if (home is! RenderRepaintBoundary ||
        card == null ||
        !frame.contains(card.center)) {
      return;
    }
    final scale = math.min(2.0, MediaQuery.devicePixelRatioOf(context));
    final returning = widget.motion.status == AnimationStatus.reverse;
    final tile = anchor!.findRenderObject() as RenderRepaintBoundary;
    scene = _CatalogScene(
      frame.size,
      card.shift(-frame.topLeft),
      home.toImageSync(pixelRatio: scale),
      returning ? tile.toImageSync(pixelRatio: scale) : null,
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.motion,
    child: widget.child,
    builder: (context, child) {
      final a = widget.motion;
      final size = MediaQuery.sizeOf(context);
      final image = scene;
      final p = progress;
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: image?.size == size ? 1 : a.value, child: child),
          if (image != null && image.size == size) ...[
            ColoredBox(
              color: (context.dark ? const Color(0xff2c2c2c) : Colors.black)
                  .withValues(alpha: p * (context.dark ? .5 : .4)),
            ),
            Positioned.fromRect(
              rect: Rect.lerp(image.target, Offset.zero & size, p)!,
              child: ClipRSuperellipse(
                key: const ValueKey('catalog-scene'),
                borderRadius: BorderRadius.circular(20 * (1 - p)),
                child: image.frame(context, p),
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// Snapshots live for this transition only. A partial fold can reverse
/// along the same path, without replacing the image under the user's finger.
class _CatalogScene {
  const _CatalogScene(this.size, this.target, this.home, this.card);
  final Size size;
  final Rect target;
  final ui.Image home;
  final ui.Image? card;

  void dispose() {
    home.dispose();
    card?.dispose();
  }

  Widget frame(BuildContext context, double p) {
    final page = RawImage(
      image: home,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
    );
    if (card == null) {
      return Opacity(opacity: math.min(1, p / .2), child: page);
    }
    return ColoredBox(
      color: context.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (p < .5)
            PositionedDirectional(
              top: 0,
              start: 0,
              width: target.width,
              height: target.height,
              child: Opacity(
                opacity: 1 - 2 * p,
                child: RawImage(image: card, fit: BoxFit.fill),
              ),
            ),
          Opacity(opacity: ((p - .2) / .7).clamp(0, 1), child: page),
        ],
      ),
    );
  }
}
