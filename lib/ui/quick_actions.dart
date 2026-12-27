import 'dart:math' as math;
import 'dart:ui' as ui;
import 'kit.dart';
import 'slot_surface.dart';

enum EntryAction { edit, copy, delete, add, select }

enum EmptyAction { paste, add }

const _enter = Duration(milliseconds: 420);
const _reveal = Interval(0, 240 / 420, curve: Curves.fastOutSlowIn);
const _blur = Interval(0, 280 / 420, curve: Curves.fastOutSlowIn);
const _lift = Interval(0, 120 / 420, curve: Curves.fastOutSlowIn);
const _exit = Duration(milliseconds: 240);

typedef _Item<T> = (NexioSymbol, String, T);
List<_Item<EntryAction>> _entryItems(bool canCopy) => [
  (NexioSymbol.edit, '编辑', EntryAction.edit),
  if (canCopy) (NexioSymbol.copy, '复制课程', EntryAction.copy),
  (NexioSymbol.delete, '删除', EntryAction.delete),
];

Future<EntryAction?> quickActions(
  BuildContext context, {
  required Rect? anchor,
  required Widget preview,
  bool canCopy = false,
  bool measured = false,
  double progress = 0,
}) => Navigator.of(context, rootNavigator: true).push(
  _ShortcutRoute(
    context,
    anchor,
    preview,
    _entryItems(canCopy),
    gap: measured ? 16 : 10,
    initial: progress,
  ),
);

Future<EmptyAction?> emptyActions(
  BuildContext context,
  Rect anchor,
  Json style, {
  required bool canPaste,
}) => Navigator.of(context, rootNavigator: true).push(
  _ShortcutRoute<EmptyAction>(
    context,
    anchor,
    SlotSurface(style, landing: true),
    [
      if (canPaste) (NexioSymbol.paste, '粘贴', EmptyAction.paste),
      (NexioSymbol.add, '添加', EmptyAction.add),
    ],
    gap: 8,
    lift: false,
  ),
);

/// Pushing a route cancels the current drag in Flutter. Paint the same menu
/// without taking the pointer until the user releases or starts moving.
class HeldShortcuts {
  HeldShortcuts(BuildContext context, Rect anchor, {required bool measured}) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final reduce = MediaQuery.disableAnimationsOf(context);
    clock = AnimationController(
      vsync: overlay,
      duration: reduce ? Duration.zero : _enter,
    )..forward();
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: ExcludeSemantics(
          child: DisplayFeatureSubScreen(
            anchorPoint: anchor.center,
            child: _ShortcutPanel(
              anchor,
              null,
              _entryItems(!measured),
              clock,
              gap: measured ? 16 : 10,
              lift: true,
              dragFrom: _dragFrom,
              onAction: (_) {},
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
  }
  late final OverlayEntry entry;
  late final AnimationController clock;
  double? _dragFrom;
  double? get progress => _dragFrom == null ? clock.value : null;

  void startDrag(VoidCallback onClosed) {
    if (clock.duration == Duration.zero || clock.value == 0) return onClosed();
    _dragFrom = clock.value;
    entry.markNeedsBuild();
    clock
        .animateBack(0, duration: const Duration(milliseconds: 250))
        .then((_) => onClosed());
  }

  void dispose() {
    entry.remove();
    entry.dispose();
    clock.dispose();
  }
}

class _ShortcutRoute<T> extends RawDialogRoute<T> {
  _ShortcutRoute(
    BuildContext context,
    Rect? anchor,
    Widget preview,
    List<_Item<T>> items, {
    required double gap,
    bool lift = true,
    this.initial = 0,
  }) : super(
         anchorPoint: anchor?.center,
         barrierLabel: MaterialLocalizations.of(
           context,
         ).modalBarrierDismissLabel,
         barrierColor: Colors.transparent,
         transitionDuration: MediaQuery.disableAnimationsOf(context)
             ? Duration.zero
             : _enter,
         transitionBuilder: (_, _, _, child) => child,
         pageBuilder: (c, motion, _) => _ShortcutPanel(
           anchor,
           preview,
           items,
           motion,
           gap: gap,
           lift: lift,
           onAction: (value) => Navigator.pop(c, value),
         ),
       );
  final double initial;
  @override
  Duration get reverseTransitionDuration =>
      transitionDuration == Duration.zero ? Duration.zero : _exit;
  @override
  AnimationController createAnimationController() =>
      super.createAnimationController()..value = initial;
}

class _ShortcutPanel<T> extends StatelessWidget {
  const _ShortcutPanel(
    this.anchor,
    this.preview,
    this.items,
    this.motion, {
    required this.gap,
    required this.lift,
    required this.onAction,
    this.dragFrom,
  });
  final Rect? anchor;
  final Widget? preview;
  final List<_Item<T>> items;
  final Animation<double> motion;
  final double gap;
  final bool lift;
  final ValueChanged<T> onAction;
  final double? dragFrom;

  Rect? _localAnchor(BuildContext context) {
    final global = anchor;
    if (global == null) return null;
    final window = MediaQuery.of(
      Navigator.of(context, rootNavigator: true).context,
    );
    final panels = DisplayFeatureSubScreen.subScreensInBounds(
      Offset.zero & window.size,
      DisplayFeatureSubScreen.avoidBounds(window),
    );
    final origin =
        panels.where((p) => p.contains(global.center)).firstOrNull?.topLeft ??
        Offset.zero;
    return global.shift(-origin);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final insets = media.padding + media.viewInsets;
    final rect = _localAnchor(context);
    final prefs = context.model.prefs;
    final bar = SoftGlass(
      radius: 20,
      material: context.glass,
      tint: context.glass.refracts
          ? (context.dark ? const Color(0x73353535) : const Color(0x8CFFFFFF))
          : context.card.withValues(alpha: context.dark ? .84 : .76),
      blur: context.glass.refracts ? 6 : 12,
      child: IconTheme(
        data: IconThemeData(color: context.ink),
        child: NexioShortcutBar(
          haptics: prefs.flag('haptic', true),
          items: [
            for (final (symbol, label, action) in items)
              NexioShortcut(
                symbol,
                context.tr(label),
                () => onAction(action),
                size: symbol == NexioSymbol.add ? 24 : 26,
              ),
          ],
        ),
      ),
    );
    final visible = motion.drive(CurveTween(curve: _reveal));
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final minX = insets.left + 4;
          final edge = size.width - insets.right - 4;
          final width = math.min(
            math.max(0.0, edge - minX),
            NexioShortcutBar.widthFor(items.length),
          );
          final x = rect?.left ?? (size.width - width) / 2;
          final flip = rect != null && x + width > edge;
          final left = (flip ? rect.right - width : x).clamp(
            minX,
            math.max(minX, edge - width),
          );
          final minY = insets.top + 4;
          final maxY = math.max(
            minY,
            size.height - insets.bottom - NexioShortcutBar.height - 4,
          );
          final top =
              ((rect?.top ?? size.height / 2) - gap - NexioShortcutBar.height)
                  .clamp(minY, maxY);
          return Stack(
            fit: StackFit.expand,
            children: [
              if (lift)
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: motion,
                    builder: (context, _) {
                      final start = dragFrom;
                      final t = motion.value;
                      final strength = start != null
                          ? _blur.transform(start) *
                                (1 -
                                    Curves.fastOutSlowIn.transform(
                                      1 - t / start,
                                    ))
                          : motion.status == AnimationStatus.reverse
                          ? Curves.fastOutSlowIn.transform(t)
                          : _blur.transform(t);
                      final sigma = 8 * strength;
                      return BackdropFilter(
                        enabled:
                            sigma > 0 && context.glass != GlassMaterial.solid,
                        filter: ui.ImageFilter.blur(
                          sigmaX: sigma,
                          sigmaY: sigma,
                        ),
                        child: ColoredBox(
                          color: context.bg.withValues(alpha: .18 * strength),
                        ),
                      );
                    },
                  ),
                ),
              if (rect != null && preview != null)
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: lift
                        ? ScaleTransition(
                            scale: MediaQuery.disableAnimationsOf(context)
                                ? kAlwaysCompleteAnimation
                                : motion
                                      .drive(CurveTween(curve: _lift))
                                      .drive(Tween(begin: .94, end: 1.08)),
                            child: preview,
                          )
                        : FadeTransition(opacity: visible, child: preview),
                  ),
                ),
              Positioned(
                left: left.toDouble(),
                top: top,
                width: width,
                child: AnimatedBuilder(
                  animation: motion,
                  child: bar,
                  builder: (_, child) {
                    final t = motion.value;
                    const enter = Cubic(.3, 1.25, .32, 1);
                    const exit = Cubic(.3, 1, .3, 1);
                    final start = dragFrom;
                    final closing = motion.status == AnimationStatus.reverse;
                    var scale = enter.transform(t);
                    var alpha = visible.value;
                    if (start != null) {
                      // The menu clears before the backdrop finishes fading.
                      final elapsed = (1 - t / start) * 250 / 120;
                      if (elapsed >= 1) return const SizedBox.shrink();
                      scale = ui.lerpDouble(
                        enter.transform(start),
                        .24,
                        exit.transform(elapsed / 2),
                      )!;
                      alpha =
                          _reveal.transform(start) *
                          (1 - Curves.fastOutSlowIn.transform(elapsed));
                    } else if (closing) {
                      scale = 1 - .76 * exit.transform(1 - t);
                      alpha = Curves.fastOutSlowIn.transform(
                        ((t - .5) * 2).clamp(0.0, 1.0),
                      );
                    }
                    return Transform.scale(
                      alignment: flip
                          ? Alignment.bottomRight
                          : Alignment.bottomLeft,
                      scale: scale,
                      child: Opacity(opacity: alpha, child: child),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
