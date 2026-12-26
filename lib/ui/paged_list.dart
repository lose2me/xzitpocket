import 'kit.dart';

typedef ListPage<T> = ({List<T> items, bool more});

/// Key this sliver by the active query. Changing the key discards outstanding
/// work with the old state, even when a previous request finishes last.
class PagedList<T> extends StatefulWidget {
  const PagedList({
    super.key,
    required this.fetch,
    required this.item,
    required this.empty,
    this.compare,
    this.include,
    this.header,
    this.spacing = 12,
    this.grouped = false,
    this.failure = '加载失败',
  });
  final Future<ListPage<T>> Function(int offset) fetch;
  final Widget Function(T value, VoidCallback remove) item;
  final Comparator<T>? compare;
  final bool Function(T value)? include;
  final Widget empty;
  final Widget? header;
  final double spacing;
  final bool grouped;
  final String failure;

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

class _PagedListState<T> extends State<PagedList<T>> {
  final records = <T>[];
  int offset = 0;
  bool more = true, loading = false, failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!mounted || loading || !more) return;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final page = await widget.fetch(offset);
      if (!mounted) return;
      offset += page.items.length;
      final include = widget.include;
      records.addAll(include == null ? page.items : page.items.where(include));
      if (widget.compare != null) records.sort(widget.compare);
      more = page.more && page.items.isNotEmpty;
    } on Exception {
      failed = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget footer() {
    if (!loading && !failed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!failed) load();
      });
    }
    if (records.isNotEmpty && !failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return NexioCard(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
      children: [
        Text(
          context.tr(failed ? widget.failure : '正在加载…'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: context.summaryColor),
        ),
        if (failed) ...[
          gap,
          NexioButton(
            context.tr('重试'),
            flat: true,
            primary: false,
            onPressed: load,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      if (widget.header != null) SliverToBoxAdapter(child: widget.header),
      if (!more && records.isEmpty) SliverToBoxAdapter(child: widget.empty),
      SliverList.builder(
        itemCount: records.length + (more ? 1 : 0),
        itemBuilder: (c, i) {
          if (i == records.length) return footer();
          final value = records[i];
          final child = widget.item(value, () {
            if (mounted) setState(() => records.remove(value));
          });
          if (!widget.grouped) {
            return Padding(
              padding: EdgeInsets.only(bottom: widget.spacing),
              child: child,
            );
          }
          const radius = Radius.circular(22);
          return DecoratedBox(
            decoration: ShapeDecoration(
              color: c.card,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.vertical(
                  top: i == 0 ? radius : Radius.zero,
                  bottom: i == records.length - 1 ? radius : Radius.zero,
                ),
              ),
            ),
            child: Column(
              children: [
                if (i > 0) const Divider(height: .5, indent: 68, endIndent: 16),
                child,
              ],
            ),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 48)),
    ],
  );
}
