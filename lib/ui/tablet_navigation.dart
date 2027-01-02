import 'dart:math' as math;

import 'kit.dart';
import 'tablet_layout.dart';

class TabletNavigation extends StatelessWidget {
  const TabletNavigation({
    super.key,
    required this.layout,
    required this.frame,
    required this.tab,
    required this.settingsOpen,
    required this.reveal,
    required this.position,
    required this.onSelected,
    required this.settings,
    required this.catalog,
    required this.courses,
    required this.away,
  });

  final TabletLayout layout;
  final NexioTabletFrame frame;
  final int tab;
  final bool settingsOpen;
  final Animation<double>? reveal;
  final Animation<double> position;
  final ValueChanged<int> onSelected;
  final VoidCallback settings, catalog, courses;
  final bool away;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final items = [
      if (!layout.comparing) NexioBarItem(NexioSymbol.album, context.tr('今日')),
      NexioBarItem(
        NexioSymbol.months,
        context.tr(layout.comparing ? '排班课表' : '课程表'),
      ),
    ];
    final gear = NexioBarItem(NexioSymbol.settings, context.tr('设置'));
    final management = [
      if (!layout.comparing) ...[
        NexioBarItem(NexioSymbol.backup, context.tr('课程管理')),
        NexioBarItem(NexioSymbol.convertFile, context.tr('切换课表')),
      ],
    ];
    final slot = layout.tabWidth(away);
    final index = settingsOpen
        ? items.length
        : layout.comparing
        ? 0
        : tab;
    final page = layout.comparing
        ? const AlwaysStoppedAnimation(0.0)
        : position;
    final progress = frame.shape;
    final side = 1 - progress;
    final narrow = layout.size.height < 360;
    final expanded = layout.mode == TabletMode.expanded;
    final ink = (context.dark ? Colors.white : Colors.black).withValues(
      alpha: .8,
    );
    void setMode(TabletMode next) => model.put('tabletNav', next.index);

    const pad = 8.0;
    final sideWidth = layout.sideWidth(frame) - TabletLayout.inset;
    final inner = sideWidth - pad * 2;
    final dockAction = PageAction(
      layout.top ? NexioSymbol.dockSide : NexioSymbol.dockTop,
      layout.top ? '切换到侧栏' : '切换到顶部导航',
      () => setMode(
        layout.top
            ? layout.canExpand
                  ? TabletMode.expanded
                  : TabletMode.rail
            : TabletMode.top,
      ),
      size: 26,
    );
    final toggle = PageAction(
      NexioSymbol.sidebar,
      expanded ? '收起侧栏' : '展开侧栏',
      () => setMode(expanded ? TabletMode.rail : TabletMode.expanded),
      size: 26,
    );
    final splitLabel = layout.split ? '切换到单页' : '切换到双栏';
    final splitIcon = layout.split
        ? NexioSymbol.singlePane
        : NexioSymbol.verticalSplit;
    void changeSplit() => model.put('tabletSplit', !layout.split);
    final split = PageAction(splitIcon, splitLabel, changeSplit, size: 24);
    final back = PageAction(
      NexioSymbol.months,
      tab == 1 ? '回到本周' : '回到今天',
      () => onSelected(tab),
    );

    Widget label(NexioBarItem item) => _NavLabel(item, ink, frame.expansion);
    Widget action(NexioBarItem item, VoidCallback onTap) => NexioPress(
      onTap: onTap,
      child: SizedBox(
        width: inner,
        height: 52,
        child: _NavLabel(item, ink, frame.expansion, managed: true),
      ),
    );
    void select(int i) => i == items.length ? settings() : onSelected(i);
    final destinations = [...items, gear];
    Widget tabs(bool top) => NexioBar(
      indicatorKey: const ValueKey('nav-selection'),
      position: reveal == null ? page : _Selection(page, reveal!, items.length),
      direction: top ? Axis.horizontal : Axis.vertical,
      index: index,
      onSelected: select,
      thickness: top ? 48 : inner,
      itemExtent: top ? slot + 8 / destinations.length : 52,
      items: destinations,
      itemBuilder: (_, item, _) =>
          top ? Center(child: _TabText(item.label, ink)) : label(item),
    );

    Widget topBar() => Row(
      children: [
        if (layout.canDock)
          Transform.translate(offset: const Offset(4, 0), child: dockAction),
        tabs(true),
        if (layout.canSplit) split,
        if (away) back,
      ],
    );

    Widget sidebar() {
      final controls = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (layout.canExpand || layout.canDock)
            SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.only(left: 10, right: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (layout.canExpand) toggle,
                    if (layout.canDock && (!layout.canExpand || inner >= 116))
                      Opacity(
                        opacity: layout.canExpand ? frame.expansion : 1,
                        child: dockAction,
                      ),
                  ],
                ),
              ),
            ),
          tabs(false),
          if (frame.expansion > 0 && !layout.comparing)
            Opacity(
              opacity: frame.expansion,
              child: Column(
                children: [
                  Divider(
                    indent: 10,
                    endIndent: 10,
                    height: 28,
                    thickness: .8,
                    color: ink.withValues(alpha: context.dark ? .12 : .08),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
                      child: Text(
                        context.tr('数据管理'),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                          color: ink.withValues(alpha: .6),
                          fontSize: 13.4,
                        ),
                      ),
                    ),
                  ),
                  action(management.first, courses),
                  action(management.last, catalog),
                ],
              ),
            ),
          if (layout.canSplit)
            if (frame.expansion > 0)
              action(
                NexioBarItem(splitIcon, context.tr(splitLabel)),
                changeSplit,
              )
            else
              split,
        ],
      );
      return Padding(
        padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + layout.bottomInset),
        child: Column(
          children: [
            Expanded(
              child: narrow
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(width: inner, child: controls),
                    )
                  : SingleChildScrollView(physics: bounce, child: controls),
            ),
            if (away)
              Align(
                alignment: expanded ? Alignment.centerLeft : Alignment.center,
                child: back,
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        left: TabletLayout.inset * side,
        top: 2 * side,
        bottom: narrow ? 0 : 12 * side,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final capsule = bounds.biggest.shortestSide * .5;
          return SoftGlass(
            radius: 18 + (capsule - 18) * progress,
            material: context.glass,
            trackPointer: false,
            tint: context.card.withValues(alpha: context.dark ? .55 : .64),
            child: progress == 0 && !layout.top
                ? sidebar()
                : progress == 1 && layout.top && frame.item(0) == 1
                ? topBar()
                : _DockFlight(
                    items: destinations,
                    frame: frame,
                    selected: index,
                    ink: ink,
                    slot: slot,
                    management: management,
                    sideWidth: sideWidth,
                    dockAction: dockAction,
                    toggle: toggle,
                    canExpand: layout.canExpand,
                    select: select,
                  ),
          );
        },
      ),
    );
  }
}

// A direct trip from Today to Settings must not show the week in between.
class _Selection extends CompoundAnimation<double> {
  _Selection(Animation<double> page, Animation<double> reveal, this.end)
    : super(first: page, next: reveal);
  final int end;

  @override
  double get value => first.value + (end - first.value) * next.value;
}

class _TabText extends StatelessWidget {
  const _TabText(this.text, this.ink, {this.managed = false});
  final String text;
  final Color ink;
  final bool managed;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(
        fontSize: 16,
        color: ink,
        fontWeight: managed ? FontWeight.w400 : FontWeight.w500,
      ),
    ),
  );
}

class _NavLabel extends StatelessWidget {
  const _NavLabel(this.item, this.ink, this.progress, {this.managed = false});
  final NexioBarItem item;
  final Color ink;
  final double progress;
  final bool managed;

  @override
  Widget build(BuildContext context) {
    final icon = NexioIcon(item.icon, size: 26, color: ink);
    if (progress == 0) {
      return Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: Center(child: icon),
      );
    }
    return Row(
      children: [
        const SizedBox(width: 21),
        icon,
        const SizedBox(width: 12),
        Flexible(
          child: Opacity(
            opacity: progress,
            child: _TabText(item.label, ink, managed: managed),
          ),
        ),
      ],
    );
  }
}

/// All three labels travel with their button. Once docked, the interactive
/// strip handles dragging, selection and accessibility just as on the rail.
class _DockFlight extends StatelessWidget {
  const _DockFlight({
    required this.items,
    required this.management,
    required this.frame,
    required this.selected,
    required this.ink,
    required this.slot,
    required this.sideWidth,
    required this.dockAction,
    required this.toggle,
    required this.canExpand,
    required this.select,
  });
  final List<NexioBarItem> items, management;
  final NexioTabletFrame frame;
  final int selected;
  final Color ink;
  final double slot, sideWidth;
  final Widget dockAction, toggle;
  final bool canExpand;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final p = frame.shape;
    final from = sideWidth - 16;
    // Keep rows apart until the delayed buttons have spread horizontally.
    // Large text needs the full tab width as soon as the panel flattens.
    final rowSpacing = 52 * (1 - p * p * p * p);
    final align = Curves.easeInOut.transform(((p - .45) / .4).clamp(0.0, 1.0));
    final width = from + (slot - from) * math.min(p / .85, 1.0);
    double travel(int index) => frame.item(index) * (1 - align) + align;
    return ClipRect(
      child: Stack(
        children: [
          if (canExpand)
            Positioned(
              top: 10,
              left: 18,
              child: Opacity(opacity: 1 - p, child: toggle),
            ),
          if (management.isNotEmpty)
            Positioned(
              top: 216,
              left: 18,
              width: from - 20,
              child: Opacity(
                opacity: (1 - p) * frame.expansion,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 28, thickness: .8),
                    const SizedBox(height: 12),
                    Text(
                      context.tr('数据管理'),
                      style: TextStyle(
                        fontSize: 13.4,
                        color: ink.withValues(alpha: .6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final (i, item) in [...items, ...management].indexed)
            Positioned(
              left: 8 + (44 + slot * math.min(i, items.length)) * travel(i),
              top: (i < items.length ? 60 : 124) * (1 - p) + rowSpacing * i,
              width: width,
              height: 52 - 4 * p,
              child: Opacity(
                opacity: i < items.length ? 1 : (1 - p) * frame.expansion,
                child: NexioPress(
                  onTap: i < items.length ? () => select(i) : null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (i == selected)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4 * (1 - p),
                            vertical: 2 + 2 * p,
                          ),
                          child: DecoratedBox(
                            key: const ValueKey('nav-selection'),
                            decoration: ShapeDecoration(
                              shape: const StadiumBorder(),
                              color: ink.withValues(
                                alpha: context.dark ? .1 : .06,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 21,
                        top: 13,
                        child: Opacity(
                          opacity: 1 - travel(i),
                          child: NexioIcon(item.icon, size: 26, color: ink),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(
                          (21 + 38 * (1 - travel(i))) * (1 - travel(i)),
                          0,
                        ),
                        child: Align(
                          alignment: Alignment(travel(i) - 1, 0),
                          child: Opacity(
                            opacity:
                                frame.expansion +
                                (1 - frame.expansion) * travel(i),
                            child: _TabText(
                              item.label,
                              ink,
                              managed: i >= items.length,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            top: 10 * (1 - p),
            left: (canExpand ? sideWidth - 58 : 18) * (1 - p) + 4 * p,
            child: dockAction,
          ),
        ],
      ),
    );
  }
}
