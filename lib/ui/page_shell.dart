import 'dart:math' as math;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'adaptive.dart';
import 'app_context.dart';
import 'page_switch.dart';
import 'preference_controls.dart';

part 'page_header.dart';
part 'page_tabs.dart';

/// The bottom action stays in its original hit box while its surface moves.
NexioButton pageButton(
  BuildContext context,
  String text, {
  required VoidCallback? onPressed,
}) => NexioButton(
  text,
  onPressed: context.withHaptic(Haptic.tap, onPressed),
  fontWeight: FontWeight.w500,
  surfaceBuilder: _actionSurface,
);

Widget _actionSurface(
  BuildContext context,
  Color fill,
  NexioButtonLight? light,
  Widget child,
) {
  final material = context.glass;
  return SoftGlass(
    backdropGroupKey: BackdropGroup.of(context)?.backdropKey,
    material: material,
    radius: 25,
    control: GlassControl.action,
    tint: material == GlassMaterial.solid
        ? fill
        : fill.withValues(alpha: context.dark ? .55 : .65),
    trackPointer: false,
    pressLight: light,
    child: child,
  );
}

class PageShell extends StatelessWidget {
  const PageShell(
    this.title, {
    super.key,
    this.children = const [],
    this.tabs,
    this.actions = const [],
    this.bottom,
    this.floatingBottom = false,
    this.embedded = false,
    this.inPanel = false,
    this.maxWidth = 840,
    this.contentTop,
    this.contentBottom,
    this.large = true,
    this.literalTitle = false,
    this.contentSliver,
    this.pinnedSliver,
    this.collapseExtent,
    this.backgroundOffset = 0,
    this.scrollController,
    this.background,
    this.foreground,
    this.close = false,
  });
  static const toolbarHeight = 52.0;
  static const _actionTopGap = 8.0;

  static bool tabletLayout(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  bool _expands(BuildContext context) => large && !tabletLayout(context);
  final String title;
  final List<Widget> children, actions;
  final PageTabs? tabs;
  final Widget? bottom, contentSliver, pinnedSliver, background, foreground;
  final ScrollController? scrollController;
  final bool literalTitle;
  final bool embedded, large, close, inPanel, floatingBottom;
  final double maxWidth, backgroundOffset;
  final double? contentTop;

  /// Minimum distance from the last row to the window edge, including
  /// system navigation. A taller bottom action takes precedence.
  final double? contentBottom;

  /// An explicit title travel keeps short pages scrollable to the compact bar.
  final double? collapseExtent;

  double _titleTravel(BuildContext context) {
    if (!_expands(context) || (embedded && actions.isEmpty && tabs == null)) {
      return 0;
    }
    // The Android bar reserves 45 dp for a 30 sp heading. Scale the heading
    // independently so nonlinear system scaling keeps the actions in place.
    final size = MediaQuery.textScalerOf(context).scale(pageTitle.fontSize!);
    final travel = collapseExtent ?? size * 1.5;
    if (embedded && actions.isEmpty) {
      return (travel + 23 - toolbarHeight).clamp(0.0, travel);
    }
    return travel;
  }

  SliverAppBar _header(
    BuildContext context,
    String name,
    double travel, [
    PreferredSizeWidget? strip,
    bool scrolled = false,
  ]) => SliverAppBar(
    pinned: true,
    forceElevated: scrolled,
    primary: !embedded || actions.isNotEmpty,
    bottom: strip,
    automaticallyImplyLeading: false,
    toolbarHeight: toolbarHeight,
    leadingWidth: 74,
    leading: embedded
        ? null
        : PageAction(
            close ? NexioSymbol.close : NexioSymbol.chevronBackward,
            close ? '关闭' : '返回',
            () => Navigator.maybePop(context),
            size: close ? 24 : 25,
          ),
    title: _expands(context)
        ? null
        : Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
    actions: [...actions, const SizedBox(width: 12)],
    expandedHeight: toolbarHeight + travel + (strip?.preferredSize.height ?? 0),
    forceMaterialTransparency: true,
    flexibleSpace: _PageHeader(
      title: _expands(context) ? name : null,
      stripHeight: strip?.preferredSize.height ?? 0,
      hasBackground: background != null,
    ),
  );

  Widget _content(BuildContext context, List<Widget> children) {
    final tablet = tabletLayout(context);
    final side = tablet ? 20.0 : 16.0;
    final ownSpacing =
        (embedded && !tablet) ||
        pinnedSliver != null ||
        children.firstOrNull is NexioSection;
    final top = contentTop ?? (ownSpacing ? 0.0 : 12.0);
    final minBottom = contentBottom ?? (floatingBottom ? 120.0 : 0.0);
    final padding = EdgeInsets.fromLTRB(
      side,
      top + (tablet && pinnedSliver == null ? 12.0 : 0),
      side,
      math.max(MediaQuery.paddingOf(context).bottom + 12, minBottom),
    );
    final content =
        contentSliver ??
        (NexioPreferenceFocus.of(context)?.title == null
            ? SliverList.list(children: children)
            : SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ));
    if (!floatingBottom || bottom == null) {
      return SliverPadding(padding: padding, sliver: content);
    }

    // With extendBody, Scaffold exposes the measured bottom bar to the body.
    // Leave room for wrapped labels without counting system navigation twice.
    return Builder(
      builder: (body) {
        final occupied = MediaQuery.paddingOf(body).bottom - _actionTopGap;
        return SliverPadding(
          padding: padding.copyWith(bottom: math.max(padding.bottom, occupied)),
          sliver: content,
        );
      },
    );
  }

  Widget _scroll(BuildContext context, String name, double travel) {
    final pages = tabs;
    final parent = pages == null ? MiuixBounce.fromDown : bounce;
    final physics = travel == 0
        ? parent
        : NexioCollapsiblePhysics(
            extent: travel,
            reduceMotion: MediaQuery.disableAnimationsOf(context),
            parent: parent,
          );
    // ScrollBehavior also updates an existing viewport when only the
    // title height or the system's reduced-motion preference changes.
    final behavior = ScrollConfiguration.of(
      context,
    ).copyWith(physics: physics, scrollbars: pages == null);
    if (pages != null) {
      return pages.build(
        context,
        behavior: behavior,
        header: (strip, scrolled) =>
            _header(context, name, travel, strip, scrolled),
        content: _content,
      );
    }
    return NexioTopBarScroll(
      child: CustomScrollView(
        controller: scrollController,
        dragStartBehavior: DragStartBehavior.down,
        scrollBehavior: behavior,
        slivers: [
          if (!embedded || actions.isNotEmpty || !_expands(context))
            _header(context, name, travel)
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 20, 20, 12),
                child: Text(name, style: pageTitle),
              ),
            ),
          ?pinnedSliver,
          _content(context, children),
          // Short result lists must still have enough travel to fold the title.
          if (travel > 0)
            SliverLayoutBuilder(
              builder: (context, box) {
                final remaining =
                    box.viewportMainAxisExtent +
                    travel -
                    box.precedingScrollExtent;
                return SliverToBoxAdapter(
                  child: SizedBox(height: remaining > 0 ? remaining : 0),
                );
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => singlePanel(
    context,
    Builder(builder: _page),
    enabled: !embedded && !inPanel,
  );

  Widget _page(BuildContext context) {
    final tablet = tabletLayout(context);
    final margin = tablet ? 36.0 : 32.0;
    final travel = _titleTravel(context);
    final name = literalTitle ? title : context.tr(title);
    Widget withBackground(Widget child) =>
        background == null && foreground == null
        ? child
        : Stack(
            fit: StackFit.expand,
            children: [?background, child, ?foreground],
          );
    return Scaffold(
      extendBody: floatingBottom,
      body: withBackground(
        SafeArea(
          top: embedded && actions.isEmpty,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: NexioTopBarMaterial(
                // A nested tab reports only the list offset, after the outer
                // viewport has consumed the entire title travel.
                threshold: (tabs == null ? travel : 0) + 10,
                backgroundOffset: backgroundOffset,
                child: _scroll(context, name, travel),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: bottom == null
          ? null
          : SafeArea(
              top: false,
              minimum: EdgeInsets.fromLTRB(
                margin,
                _actionTopGap,
                margin,
                MediaQuery.viewPaddingOf(context).bottom + 20,
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: tablet ? 768 : 510),
                  // Keep slide and press updates local to the floating action.
                  child: RepaintBoundary(child: bottom!),
                ),
              ),
            ),
    );
  }
}
