import '../../data/updates/history.dart';
import '../grouped_row.dart';
import '../kit.dart';

class ChangeHistoryPage extends StatefulWidget {
  const ChangeHistoryPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<ChangeHistoryPage> createState() => _HistoryState();
}

class _HistoryState extends State<ChangeHistoryPage> {
  final expanded = {0, 1, 2};
  @override
  Widget build(BuildContext context) => FutureBuilder<List<ReleaseHistory>>(
    future: ReleaseHistory.entries,
    initialData: ReleaseHistory.loaded,
    builder: (c, s) {
      final records = s.data;
      return PageShell(
        '更新日志',
        embedded: widget.embedded,
        contentSliver: records == null
            ? SliverToBoxAdapter(
                child: Center(
                  child: s.hasError
                      ? Text(c.tr('加载失败'))
                      : const CircularProgressIndicator(),
                ),
              )
            : SliverList.builder(
                itemCount: records.length,
                itemBuilder: (c, i) => GroupedRow(
                  first: i == 0,
                  last: i == records.length - 1,
                  child: _HistoryRow(
                    records[i],
                    expanded: expanded.contains(i),
                    toggle: () => setState(() {
                      if (!expanded.remove(i)) expanded.add(i);
                    }),
                  ),
                ),
              ),
      );
    },
  );
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(
    this.record, {
    required this.expanded,
    required this.toggle,
  });
  final ReleaseHistory record;
  final bool expanded;
  final VoidCallback toggle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        expanded: expanded,
        child: NexioPress(
          onTap: toggle,
          scale: .984,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 18, 17),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    record.tag,
                    style: heading.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                Expanded(
                  child: Text(
                    record.date,
                    style: TextStyle(fontSize: 14, color: context.actionColor),
                    textAlign: TextAlign.end,
                  ),
                ),
                AnimatedRotation(
                  turns: expanded ? .25 : -.25,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: NexioIcon(
                    NexioSymbol.chevronForward,
                    size: 16,
                    color: context.actionColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      NexioCardExpand(
        visible: expanded,
        builder: (c) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 2,
            children: [
              for (final change in record.changes(Strings.of(c)))
                Text(
                  change,
                  style: TextStyle(
                    color: c.actionColor,
                    fontSize: 14,
                    height: 22 / 14,
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}
