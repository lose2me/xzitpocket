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

  double get maxRail => math.min(
    292,
    room -
        (hinge != null
            ? 275
            : split
            ? 820
            : 398),
  );
  bool get canExpand => maxRail >= 216 && size.height >= 420;
  TabletMode get mode {
    // Keep at least 240 dp for Today. On a narrow book panel the controls
    // dock above it so neither the calendar nor a button crosses the hinge.
    if (hinge != null && room < 240 + 88) return TabletMode.top;
    final desired =
        TabletMode.values[preferences.integer('tabletNav').clamp(0, 2)];
    if (desired == TabletMode.top && canDock) return desired;
    if (desired == TabletMode.expanded && canExpand) return desired;
    return TabletMode.rail;
  }

  bool get top => mode == TabletMode.top;
  bool get floating => top && size.width >= 940 && !split;
  double get rail => !wide || top
      ? 0
      : mode == TabletMode.expanded
      ? maxRail
      : 88;
  double get topInset => top && !floating ? 56 : 0;

  double divider(double rail) =>
      hinge?.left ?? rail + ((size.width - rail) * .35).clamp(280, 520);
}

class TabletNavigation extends StatelessWidget {
  const TabletNavigation({
    super.key,
    required this.layout,
    required this.rail,
    required this.tab,
    required this.position,
    required this.onSelected,
    required this.settings,
    this.settingsKey,
    required this.catalog,
    required this.courses,
    required this.away,
  });

  final TabletLayout layout;
  final double rail;
  final int tab;
  final Animation<double> position;
  final ValueChanged<int> onSelected;
  final VoidCallback settings, catalog, courses;
  final Key? settingsKey;
  final bool away;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final top = layout.top;
    final expanded = rail >= 208;
    final compact = layout.size.height < 360;
    final inset = top ? 0.0 : 10.0;
    final contentWidth = (rail - inset * 2).clamp(52.0, 280.0);

    void mode(TabletMode next) => m.put('tabletNav', next.index);
    Widget row(NexioSymbol symbol, String text, VoidCallback tap) {
      final title = context.tr(text);
      return NexioPress(
        key: symbol == NexioSymbol.settings ? settingsKey : null,
        label: title,
        onTap: tap,
        child: SizedBox(
          width: top ? 50 : contentWidth,
          height: top ? 46 : 52,
          child: expanded
              ? _RailLabel(symbol, title)
              : Center(child: NexioIcon(symbol, size: 23)),
        ),
      );
    }

    final toggles = [
      if (top && layout.canDock || layout.canExpand)
        PageAction(
          NexioSymbol.sidebar,
          expanded
              ? '收起侧栏'
              : top
              ? '切换到侧栏'
              : '展开侧栏',
          () => mode(
            expanded || !layout.canExpand
                ? TabletMode.rail
                : TabletMode.expanded,
          ),
          size: 22,
        ),
      if (!top && layout.canDock && (expanded || !layout.canExpand))
        PageAction(
          NexioSymbol.horizontalSplit,
          '切换到顶部导航',
          () => mode(TabletMode.top),
          size: 22,
        ),
    ];
    final tabs = NexioBar(
      indicatorKey: const ValueKey('nav-selection'),
      position: m.comparing ? null : position,
      direction: top ? Axis.horizontal : Axis.vertical,
      index: m.comparing ? 0 : tab,
      onSelected: onSelected,
      thickness: top ? 46 : contentWidth,
      itemExtent: top
          ? math.min(96.0, (layout.room - 112) / 2)
          : expanded
          ? 52
          : 60,
      items: m.comparing
          ? [NexioBarItem(NexioSymbol.months, context.tr('排班课表'))]
          : [
              NexioBarItem(NexioSymbol.album, context.tr('今日')),
              NexioBarItem(NexioSymbol.months, context.tr('课程表')),
            ],
      itemBuilder: expanded
          ? (_, item, _) => _RailLabel(item.icon, item.label)
          : top
          ? (_, item, _) => Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(item.label, style: heading),
                ),
              ),
            )
          : null,
    );
    final gear = row(NexioSymbol.settings, '设置', settings);
    final splitLabel = layout.split ? '切换到单页' : '切换到双栏';
    void changeSplit() => m.put('tabletSplit', !layout.split);
    final split = expanded
        ? row(
            layout.split ? NexioSymbol.singlePane : NexioSymbol.verticalSplit,
            splitLabel,
            changeSplit,
          )
        : PageAction(
            layout.split ? NexioSymbol.singlePane : NexioSymbol.verticalSplit,
            splitLabel,
            changeSplit,
            size: 23,
          );
    final back = SizedBox.square(
      dimension: 46,
      child: away
          ? PageAction(NexioSymbol.months, '回到今天', () => onSelected(tab))
          : null,
    );
    Widget glass(Widget child) => SoftGlass(
      radius: top ? 26 : 18,
      material: context.glass,
      trackPointer: false,
      tint: context.card.withValues(alpha: context.dark ? .55 : .64),
      child: child,
    );
    if (top) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Center(
          heightFactor: 1,
          child: glass(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...toggles,
                tabs,
                gear,
                if (layout.canSplit) split,
                if (away) back,
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        inset,
        compact ? 0 : 8,
        inset,
        compact ? 0 : 8,
      ),
      child: glass(
        LayoutBuilder(
          builder: (context, box) {
            final controls = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (toggles.isNotEmpty)
                  Row(
                    mainAxisAlignment: expanded
                        ? MainAxisAlignment.spaceBetween
                        : MainAxisAlignment.center,
                    children: toggles,
                  ),
                tabs,
                gear,
                if (layout.canSplit) split,
                if (expanded && !m.comparing) ...[
                  const Divider(indent: 16, endIndent: 16, height: 32),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                      child: Text(
                        context.tr('数据管理'),
                        style: TextStyle(
                          color: context.secondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  row(NexioSymbol.layers, '课程管理', courses),
                  row(NexioSymbol.convertFile, '切换课表', catalog),
                ],
              ],
            );
            return Column(
              children: [
                Expanded(
                  child: compact
                      ? FittedBox(fit: BoxFit.scaleDown, child: controls)
                      : SingleChildScrollView(physics: bounce, child: controls),
                ),
                Align(
                  alignment: expanded ? Alignment.centerLeft : Alignment.center,
                  child: back,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RailLabel extends StatelessWidget {
  const _RailLabel(this.icon, this.title);
  final NexioSymbol icon;
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: Row(
      children: [
        NexioIcon(icon, size: 23),
        const SizedBox(width: 14),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(title, style: heading, maxLines: 1),
          ),
        ),
      ],
    ),
  );
}
