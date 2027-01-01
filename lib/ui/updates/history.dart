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
                  indent: 18,
                  endIndent: 18,
                  first: i == 0,
                  last: i == records.length - 1,
                  child: _HistoryRow(
                    records[i],
                    padding: EdgeInsetsDirectional.fromSTEB(
                      20,
                      i == 0 ? 20 : 17,
                      18,
                      i == records.length - 1 ? 20 : 17,
                    ),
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
    required this.padding,
    required this.toggle,
  });
  final ReleaseHistory record;
  final bool expanded;
  final EdgeInsetsGeometry padding;
  final VoidCallback toggle;
  @override
  Widget build(BuildContext context) => Semantics(
    expanded: expanded,
    child: NexioPress(
      onTap: toggle,
      scale: .984,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: padding,
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    record.tag,
                    style: heading.copyWith(
                      fontWeight: FontWeight.w500,
                      height: 20 / 17,
                    ),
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
                      : const Duration(milliseconds: 200),
                  curve: Curves.fastOutSlowIn,
                  child: NexioIcon(
                    NexioSymbol.chevronForward,
                    size: 16,
                    color: context.actionColor,
                  ),
                ),
              ],
            ),
          ),
          NexioCardExpand(
            visible: expanded,
            builder: (c) => Padding(
              // Keep the Android text column and wrap continuations to its leading edge.
              padding: EdgeInsetsDirectional.only(
                start: 18 + MediaQuery.textScalerOf(c).scale(8),
                end: 18,
                bottom: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  for (final change in record.changes(Strings.of(c)))
                    Text(
                      change,
                      strutStyle: const StrutStyle(
                        fontSize: 14,
                        height: 22 / 14,
                        forceStrutHeight: true,
                      ),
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
      ),
    ),
  );
}
