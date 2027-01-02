import 'dart:math' as math;
import 'kit.dart';
import 'adaptive.dart';

enum TabletMode { rail, expanded, top }

/// Persist the requested navigation mode independently from the type that
/// fits the current window. A folded display must not erase that preference.
class TabletLayout {
  TabletLayout({
    required this.size,
    required this.hinge,
    required this.titleSize,
    required this.windowWidth,
    required this.bottomInset,
    required this.preferences,
    required this.comparing,
  });

  factory TabletLayout.of(BuildContext context, {Size? size}) {
    final model = context.model;
    final padding = MediaQuery.paddingOf(context);
    final viewport = size ?? MediaQuery.sizeOf(context);
    return TabletLayout(
      size: Size(
        viewport.width - padding.horizontal,
        viewport.height - padding.vertical,
      ),
      windowWidth: viewport.width,
      bottomInset: padding.bottom,
      titleSize: MediaQuery.textScalerOf(context).scale(barTitle.fontSize!),
      preferences: model.prefs,
      comparing: model.comparing,
      hinge: model.comparing
          ? null
          : verticalHinge(context)?.shift(Offset(-padding.left, 0)),
    );
  }

  final Size size;
  final Json preferences;
  final Rect? hinge;
  final bool comparing;
  final double titleSize, windowWidth, bottomInset;

  bool get immersive => preferences.integer('mode') == 1;
  bool get tablet => wide && !immersive;
  bool get compact => size.height < 500;
  bool get wide => hinge != null || size.width >= 600 && size.height >= 208;
  bool get canSplit =>
      wide && size.width >= 1050 && hinge == null && !comparing;
  bool get split =>
      !comparing &&
      (hinge != null || canSplit && preferences.flag('tabletSplit', true));
  bool get canDock => hinge == null;
  double get room => hinge?.left ?? size.width;

  static const inset = 12.0;
  static const collapsed = 84 + inset;
  static const minExpanded = 200 + inset;

  bool get overlay => hinge == null && size.height > size.width;
  double get maxRail => _expandedWidth(room);
  double _expandedWidth(double width) => math.min(
    (width * .22).clamp(minExpanded, 292.0),
    overlay
        ? room
        : room -
              (hinge != null
                  ? 275
                  : split
                  ? 820
                  : 398),
  );
  bool get canExpand => maxRail >= minExpanded && size.height >= 420;
  TabletMode get mode {
    // Keep at least 240 dp for Today. On a narrow book panel the controls
    // dock above it so neither the calendar nor a button crosses the hinge.
    if (hinge != null && room < 240 + collapsed) return TabletMode.top;
    final desired =
        TabletMode.values[preferences.integer('tabletNav').clamp(0, 2)];
    if (desired == TabletMode.top && canDock) return desired;
    if (desired == TabletMode.expanded && canExpand) return desired;
    return TabletMode.rail;
  }

  bool get top => mode == TabletMode.top;
  // Reserve the longer of the date title and three actions, plus room for
  // the return button so changing weeks cannot move the entire timetable.
  double get dockInset {
    final flank = math.max(172.0, 58 + 8 * titleSize);
    return !split && room >= topWidth(true) + 2 * flank ? 0 : 56;
  }

  double get topInset => top ? dockInset : 0;
  double get contentStart {
    if (!tablet || top) return 0;
    return !overlay && mode == TabletMode.expanded ? _expandedInset : collapsed;
  }

  // The panel itself fits inside the safe area. The original landscape grid
  // reserves its share of the full window, including a left display cutout.
  double get _expandedInset => split ? maxRail : _expandedWidth(windowWidth);
  double sideWidth(NexioTabletFrame frame) =>
      collapsed + (maxRail - collapsed) * frame.expansion;

  double contentOffset(NexioTabletFrame frame) {
    if (!tablet) return 0;
    final rail = overlay
        ? collapsed
        : collapsed + (_expandedInset - collapsed) * frame.expansion;
    return rail * (1 - frame.slide).clamp(0.0, 1.0) - contentStart;
  }

  int get _slots => comparing ? 2 : 3;
  double _controls(bool away) =>
      8.0 + 48 * ((canDock ? 1 : 0) + (canSplit ? 1 : 0) + (away ? 1 : 0));
  double tabWidth(bool away) =>
      math.min(78.0, (room - _controls(away)) / _slots);
  double topWidth(bool away) => _controls(away) + tabWidth(away) * _slots;

  Rect panel(NexioTabletFrame frame, bool away) {
    final bar = topWidth(away);
    final side = sideWidth(frame);
    // The surface runs behind a translucent taskbar. Its controls stay
    // inside the usable height, even when the taskbar is visible.
    final height = size.height + bottomInset;
    return Rect.fromLTWH(
      (room - bar) * .5 * frame.slide + inset * (frame.shape - frame.slide),
      2 * (frame.shape - frame.lift),
      side + (bar - side) * frame.shape,
      height + (48 - height) * frame.shape + 8 * frame.landing,
    );
  }

  double divider(double rail) =>
      hinge?.left ?? rail + ((size.width - rail) * .35).clamp(280, 520);
}
