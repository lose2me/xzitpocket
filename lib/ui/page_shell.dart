import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'adaptive.dart';
import 'app_context.dart';
import 'page_switch.dart';
import 'preference_controls.dart';

part 'page_header.dart';
part 'page_tabs.dart';

class PageShell extends StatelessWidget {
  const PageShell(
    this.title, {
    super.key,
    this.children = const [],
    this.tabs,
    this.actions = const [],
    this.bottom,
    this.floatingBottom = false,
    this.bottomGlass = true,
    this.embedded = false,
    this.inPanel = false,
    this.maxWidth = 680,
    this.contentTop,
    this.contentBottom,
    this.large = true,
    this.literalTitle = false,
    this.contentSliver,
    this.pinnedSliver,
    this.scrollController,
    this.background,
    this.foreground,
    this.close = false,
  });
  final String title;
  final List<Widget> children, actions;
  final PageTabs? tabs;
  final Widget? bottom, contentSliver, pinnedSliver, background, foreground;
  final ScrollController? scrollController;
  final bool literalTitle;
  final bool embedded, large, close, inPanel, floatingBottom, bottomGlass;
  final double maxWidth;
  final double? contentTop, contentBottom;

  double _expandedHeight(BuildContext context) {
    if (!large) return 52;
    // The Android bar reserves 45 dp for a 30 sp heading. Scale the heading
    // independently so nonlinear system scaling keeps the actions in place.
    final size = MediaQuery.textScalerOf(context).scale(pageTitle.fontSize!);
    final toolbar = embedded && actions.isEmpty ? 23.0 : 52.0;
    return toolbar + size * 1.5;
  }

  SliverAppBar _header(
    BuildContext context,
    String name, [
    PreferredSizeWidget? strip,
    bool scrolled = false,
  ]) => SliverAppBar(
    pinned: true,
    forceElevated: scrolled,
    primary: !embedded || actions.isNotEmpty,
    bottom: strip,
    automaticallyImplyLeading: false,
    toolbarHeight: 52,
    leadingWidth: 74,
    leading: embedded
        ? null
        : PageAction(
            close ? NexioSymbol.close : NexioSymbol.chevronBackward,
            close ? '关闭' : '返回',
            () => Navigator.maybePop(context),
            size: close ? 24 : 25,
            raised: !large && pinnedSliver != null,
          ),
    title: large ? null : Text(name),
    actions: [...actions, const SizedBox(width: 12)],
    expandedHeight:
        _expandedHeight(context) + (strip?.preferredSize.height ?? 0),
    forceMaterialTransparency: true,
    flexibleSpace: _PageHeader(
      title: large ? name : null,
      stripHeight: strip?.preferredSize.height ?? 0,
      hasBackground: background != null,
    ),
  );

  Widget _content(BuildContext context, List<Widget> children) => SliverPadding(
    padding: EdgeInsets.fromLTRB(
      16,
      contentTop ??
          (embedded ||
                  pinnedSliver != null ||
                  children.firstOrNull is NexioSection
              ? 0
              : 12),
      16,
      MediaQuery.paddingOf(context).bottom +
          (contentBottom ?? (floatingBottom ? 84 : 12)),
    ),
    sliver:
        contentSliver ??
        (NexioPreferenceFocus.of(context)?.title == null
            ? SliverList.list(children: children)
            : SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              )),
  );

  Widget _scroll(BuildContext context, String name) {
    final pages = tabs;
    if (pages != null) {
      return pages.build(
        context,
        header: (strip, scrolled) => _header(context, name, strip, scrolled),
        content: _content,
      );
    }
    return CustomScrollView(
      controller: scrollController,
      dragStartBehavior: DragStartBehavior.down,
      physics: MiuixBounce.fromDown,
      slivers: [
        if (!embedded || actions.isNotEmpty || !large)
          _header(context, name)
        else
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 20, 12),
              child: Text(name, style: pageTitle),
            ),
          ),
        ?pinnedSliver,
        _content(context, children),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = literalTitle ? title : context.tr(title);
    Widget withBackground(Widget child) =>
        background == null && foreground == null
        ? child
        : Stack(
            fit: StackFit.expand,
            children: [?background, child, ?foreground],
          );
    return singlePanel(
      context,
      Scaffold(
        extendBody: floatingBottom,
        body: withBackground(
          SafeArea(
            top: embedded && actions.isEmpty,
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: NexioTopBarMaterial(
                  child: NexioTopBarScroll(child: _scroll(context, name)),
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
                  32,
                  8,
                  32,
                  MediaQuery.viewPaddingOf(context).bottom + 18,
                ),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 510),
                    child: floatingBottom && bottomGlass
                        ? Stack(
                            children: [
                              Positioned.fill(
                                child: SoftGlass(
                                  radius: 28,
                                  material: context.glass,
                                  blur: 10,
                                  shadow: false,
                                  trackPointer: false,
                                  tint: context.bg.withValues(alpha: .26),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              bottom!,
                            ],
                          )
                        : bottom!,
                  ),
                ),
              ),
      ),
      enabled: !embedded && !inPanel,
    );
  }
}
