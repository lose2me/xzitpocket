part of 'page_shell.dart';

/// A single collapsing title and a pinned selector. Each page owns its
/// vertical position, so a long export list cannot shift the import page.
class PageTabs {
  const PageTabs(
    this.labels,
    this.index,
    this.onChanged,
    this.rows, {
    this.busy = false,
  });
  final bool busy;
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<Widget> Function(int page) rows;

  Widget build(
    BuildContext context, {
    required ScrollBehavior behavior,
    required Widget Function(PreferredSizeWidget, bool) header,
    required Widget Function(BuildContext, List<Widget>) content,
  }) {
    final height = NexioSegmentedControl.heightOf(context) + 8;
    return NestedScrollView(
      dragStartBehavior: DragStartBehavior.down,
      scrollBehavior: behavior,
      headerSliverBuilder: (context, scrolled) => [
        SliverOverlapAbsorber(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          sliver: header(
            PreferredSize(
              preferredSize: Size.fromHeight(height),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (scrolled)
                      Positioned.fill(
                        child: SoftGlass(
                          material: context.glass,
                          trackPointer: false,
                          tint: context.card.withValues(alpha: .48),
                          radius: height / 2,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    Segments(labels, index, onChanged, transparent: scrolled),
                    if (busy && ModalRoute.isCurrentOf(context) == true)
                      const Positioned(
                        bottom: 0,
                        left: 18,
                        right: 18,
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                  ],
                ),
              ),
            ),
            scrolled,
          ),
        ),
      ],
      body: HorizontalPageSwitch(
        count: labels.length,
        index: index,
        onChanged: onChanged,
        builder: (context, page) => NexioTopBarScroll(
          active: page == index,
          child: CustomScrollView(
            key: PageStorageKey(page),
            primary: true,
            dragStartBehavior: DragStartBehavior.down,
            physics: bounce,
            slivers: [
              SliverOverlapInjector(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
              ),
              content(context, rows(page)),
            ],
          ),
        ),
      ),
    );
  }
}
