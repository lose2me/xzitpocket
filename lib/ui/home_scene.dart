import 'package:flutter/foundation.dart' show ValueListenable;
import 'adaptive.dart';
import 'catalog_route.dart';
import 'chrome.dart';
import 'drag_preview.dart';
import 'home_motion.dart';
import 'kit.dart';
import 'page_morph.dart';
import 'tablet_layout.dart';
import 'tablet_navigation.dart';
import 'wallpaper.dart';
import 'course_manager.dart';

/// Layout of the two pagers and their shared navigation. The page widgets are
/// measured at their target size once. Only their position follows the rail.
class HomeScene extends StatelessWidget {
  const HomeScene({
    super.key,
    required this.tab,
    required this.week,
    required this.away,
    required this.style,
    required this.preview,
    required this.chrome,
    required this.dragging,
    required this.gear,
    required this.onSelected,
    required this.openSettings,
    required this.settingsOpen,
    required this.settingsPage,
    required this.buildToday,
    required this.buildWeek,
    required this.buildHeader,
  });
  final int tab, week;
  final bool away, preview;
  final Json style;
  final ScheduleChrome chrome;
  final ValueListenable<WeekDrag?> dragging;
  final NexioMorphBackdrop gear;
  final ValueChanged<int> onSelected;
  final VoidCallback openSettings;
  final bool settingsOpen;
  final Widget Function(double? start) settingsPage;
  final Widget Function({required bool wide, required double barHeight})
  buildToday;
  final Widget Function(double barHeight) buildWeek;
  final Widget Function(int page, TabletLayout layout, double width)
  buildHeader;

  Widget _phoneBar(
    BuildContext context,
    Animation<double> position,
    double width,
  ) {
    final shift = context.model.comparing;
    final switches = SoftGlass(
      material: context.glass,
      radius: 32,
      control: GlassControl.bar,
      child: NexioBar(
        indicatorKey: const ValueKey('nav-selection'),
        position: shift ? null : position,
        index: shift ? 0 : tab,
        onSelected: onSelected,
        itemExtent: width,
        items: shift
            ? [NexioBarItem(NexioSymbol.months, context.tr('排班课表'))]
            : [
                NexioBarItem(NexioSymbol.album, context.tr('今日')),
                NexioBarItem(NexioSymbol.months, context.tr('课程表')),
              ],
      ),
    );
    final cog = NexioPress(
      label: context.tr('设置'),
      onTap: openSettings,
      child: SoftGlass(
        material: context.glass,
        radius: 30,
        control: GlassControl.button,
        child: SizedBox.square(
          dimension: 56,
          child: Center(
            child: NexioIcon(
              NexioSymbol.settings,
              size: 28,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: .8),
            ),
          ),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [switches, const SizedBox(width: 10), gear.source(cog)],
    );
  }

  // The settings pages have their own toolbar. Reserve its full height
  // below the dock, even when the schedule can share the navigation row.
  Widget _settingsPane(
    TabletLayout layout,
    EdgeInsets padding,
    double height,
    ValueListenable<NexioTabletFrame> motion,
    Animation<double> reveal,
  ) {
    final rail = layout.contentStart;
    final top = layout.top ? padding.top + 56 : 0.0;
    return ValueListenableBuilder(
      key: const ValueKey('tablet-settings'),
      valueListenable: motion,
      builder: (context, frame, child) {
        final dy = layout.tablet
            ? frame.shape * 56 - (layout.top ? 56 : 0)
            : 0.0;
        return Positioned(
          left: rail + layout.contentOffset(frame),
          width: layout.size.width - rail,
          top: top + dy,
          height: height - top,
          child: child!,
        );
      },
      child: ExcludeFocus(
        excluding: !settingsOpen,
        child: IgnorePointer(
          ignoring: !settingsOpen,
          child: AnimatedBuilder(
            animation: reveal,
            builder: (_, child) => PaneFade(reveal.value, child: child!),
            child: RepaintBoundary(
              child: settingsPage(layout.tablet ? padding.left + rail : null),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _layout);

  Widget _layout(BuildContext context, BoxConstraints constraints) {
    final padding = MediaQuery.paddingOf(context);
    final layout = TabletLayout.of(context, size: constraints.biggest);
    final w = layout.size.width;
    final split = layout.split;
    final tablet = layout.tablet;
    final immersive = layout.immersive;
    final wallpaper = style.str('wallpaper').isNotEmpty;
    final bottom = floatingBarBottom(padding);
    final navWidth = (w * .21).clamp(67.0, 98.0);
    final docked = tablet && layout.topInset > 0;
    final showReturn = away && !settingsOpen;
    final sceneTop = docked ? layout.topInset + padding.top : 0.0;
    final controlsTop = docked ? 0.0 : padding.top;
    final barHeight = ScheduleHeader.extent(layout.compact) + controlsTop;
    final rail = layout.contentStart;
    final divider = layout.divider(rail);
    final weekStart = split ? divider + (layout.hinge?.width ?? 0) : rail;
    final today = layout.comparing
        ? null
        : buildToday(wide: layout.wide, barHeight: barHeight);
    final grid = buildWeek(barHeight);

    return NexioTabletMotion(
      // A narrow hinge forces a new pose. Never slide through the fold
      // using bounds from the previous, wider display.
      enabled: tablet && (layout.canDock || layout.canExpand),
      expanded: tablet && layout.mode != TabletMode.rail && layout.canExpand,
      docked: tablet && layout.top,
      itemCount: layout.comparing ? 2 : 5,
      builder: (context, motion) {
        return HomeMotion(
          tab: tab,
          settingsOpen: settingsOpen,
          wide: layout.wide,
          width: w,
          onSwipe: layout.wide || split || layout.comparing ? null : onSelected,
          builder: (position, reveal, wrapHeader) {
            Widget pane(int page) {
              final day = page == 0;
              final left = day ? rail : weekStart;
              final right = split && day ? w - divider : 0.0;
              final header = buildHeader(page, layout, w - left - right);
              return ValueListenableBuilder(
                key: ValueKey(page),
                valueListenable: motion,
                builder: (context, frame, child) {
                  final fixed = layout.hinge != null && !day;
                  final dx = fixed ? 0.0 : layout.contentOffset(frame);
                  final dy = tablet
                      ? frame.shape * layout.dockInset - layout.topInset
                      : 0.0;
                  return Positioned(
                    left: left + dx,
                    width: w - left - right,
                    top: sceneTop + dy,
                    height: constraints.maxHeight - sceneTop,
                    child: child!,
                  );
                },
                child: ClipRect(
                  child: HomePane(
                    page: page,
                    active: tab,
                    reveal: reveal,
                    settingsOpen: settingsOpen,
                    position: position,
                    wide: layout.wide,
                    split: split,
                    child: ColoredBox(
                      color: wallpaper
                          ? Colors.transparent
                          : day
                          ? context.bg
                          : chrome.background,
                      child: NexioTopBarMaterial(
                        child: Stack(
                          key: ValueKey('home-page-$page'),
                          fit: StackFit.expand,
                          children: [
                            if (day) ...[
                              today!,
                              Positioned(
                                left: 0,
                                right: 0,
                                top: 0,
                                child: ScheduleBarShade(
                                  height: barHeight,
                                  chrome: wallpaper
                                      ? chrome
                                      : ScheduleChrome(context, const {}),
                                  wallpaper: wallpaper,
                                ),
                              ),
                            ] else
                              grid,
                            Positioned(
                              left: 0,
                              right: 0,
                              top: controlsTop,
                              child: wrapHeader(header),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            return Wallpaper(
              style: style,
              motion: position,
              preview: preview,
              child: SafeArea(
                top: false,
                bottom: false,
                child: Stack(
                  children: [
                    if (!layout.comparing) pane(1 - tab),
                    pane(tab),
                    if (reveal != null)
                      _settingsPane(
                        layout,
                        padding,
                        constraints.maxHeight,
                        motion,
                        reveal,
                      ),
                    if (tablet && layout.overlay && layout.canExpand)
                      Positioned.fill(
                        child: ValueListenableBuilder(
                          valueListenable: motion,
                          builder: (context, frame, _) {
                            final alpha = frame.expansion * (1 - frame.shape);
                            if (alpha == 0) return const SizedBox.shrink();
                            return ModalBarrier(
                              color: Colors.black.withValues(
                                alpha: .12 * alpha,
                              ),
                              semanticsLabel: context.tr('收起侧栏'),
                              onDismiss: () => context.model.put(
                                'tabletNav',
                                TabletMode.rail.index,
                              ),
                            );
                          },
                        ),
                      ),
                    if (tablet)
                      ValueListenableBuilder(
                        key: const ValueKey('tablet-navigation'),
                        valueListenable: motion,
                        builder: (context, frame, _) {
                          final bounds = layout.panel(frame, showReturn);
                          return Positioned.fromRect(
                            rect: bounds.shift(Offset(0, padding.top)),
                            child: TabletNavigation(
                              layout: layout,
                              frame: frame,
                              tab: tab,
                              settingsOpen: settingsOpen,
                              reveal: reveal,
                              position: position,
                              onSelected: onSelected,
                              settings: openSettings,
                              catalog: () => CatalogRoute.open(context),
                              courses: () => CourseManager.open(context),
                              away: showReturn,
                            ),
                          );
                        },
                      ),
                    if (!settingsOpen && !layout.wide && !immersive)
                      Positioned(
                        key: const ValueKey('phone-navigation'),
                        bottom: bottom,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _phoneBar(context, position, navWidth),
                        ),
                      ),
                    if (!settingsOpen && immersive && !layout.comparing)
                      Positioned(
                        key: const ValueKey('immersive-navigation'),
                        right: 14,
                        bottom: bottom,
                        child: SoftGlass(
                          material: context.glass,
                          control: GlassControl.button,
                          child: PageAction(
                            NexioSymbol.replace,
                            '切换视图',
                            () => onSelected(1 - tab),
                          ),
                        ),
                      ),
                    if (!settingsOpen &&
                        !tablet &&
                        !layout.comparing &&
                        !preview)
                      Positioned(
                        key: const ValueKey('return-to-now'),
                        left: split && tab == 1 ? weekStart : 0,
                        right: split && tab == 0 ? w - divider : 0,
                        bottom: bottom + (immersive ? 0 : 68),
                        child: Center(
                          child: ValueListenableBuilder(
                            valueListenable: dragging,
                            builder: (context, drag, _) => ReturnToNow(
                              visible: away && drag == null,
                              week: tab == 1,
                              accent: context.accent,
                              navWidth: immersive ? null : navWidth,
                              onTap: () => onSelected(tab),
                            ),
                          ),
                        ),
                      ),
                    if (!layout.comparing && !preview && (tab == 1 || split))
                      Positioned.fill(
                        key: const ValueKey('weekly-drag-hints'),
                        left: weekStart,
                        top: sceneTop,
                        child: WeekDragHint(
                          status: dragging,
                          week: week,
                          bottom: bottom + (tablet || immersive ? 14 : 64),
                          accent: context.accent,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
