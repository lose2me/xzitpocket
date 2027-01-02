import '../../data/feedback.dart';
import '../empty_state.dart';
import '../kit.dart';
import '../paged_list.dart';
import 'filter.dart';

class FeedbackHistory extends StatefulWidget {
  const FeedbackHistory({
    super.key,
    required this.client,
    this.roadmap = false,
    this.embedded = false,
    this.onWrite,
  });
  final FeedbackClient client;
  final bool roadmap, embedded;
  final VoidCallback? onWrite;
  @override
  State<FeedbackHistory> createState() => _HistoryState();
}

class _HistoryState extends State<FeedbackHistory> {
  final scroll = ScrollController();
  static const kinds = [null, FeedbackKind.feature, FeedbackKind.bug];
  int filter = 0;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void choose(int index) {
    if (index == filter) return;
    if (scroll.offset > 45) scroll.jumpTo(45);
    setState(() => filter = index);
  }

  @override
  Widget build(BuildContext context) {
    final roadmap = widget.roadmap;
    final kind = kinds[filter];
    return PageShell(
      roadmap ? '开发进度' : '我的反馈',
      embedded: widget.embedded,
      scrollController: scroll,
      pinnedSliver: roadmap
          ? FeedbackFilter(const ['全部', '新功能', 'Bug 修复'], filter, choose)
          : null,
      contentTop: roadmap ? 26 : 12,
      contentSliver: PagedList<FeedbackItem>(
        key: ValueKey(filter),
        fetch: (offset) => roadmap
            ? widget.client.roadmap(kind: kind, offset: offset)
            : widget.client.mine(),
        compare: roadmap ? FeedbackItem.compare : null,
        include: kind == null ? null : (item) => item.kind == kind,
        empty: !roadmap
            ? PageEmptyState(
                NexioSymbol.messages,
                '还没有提交过反馈',
                '在这里查看回复和处理进度',
                action: NexioButton(
                  context.tr('写反馈'),
                  flat: true,
                  onPressed: context.withHaptic(
                    Haptic.tap,
                    widget.onWrite ?? () => Navigator.maybePop(context),
                  ),
                ),
              )
            : kind == null
            ? const PageEmptyState(
                NexioSymbol.tasks,
                '暂无公开进度',
                '新功能和修复进度会显示在这里',
              )
            : const PageEmptyState(NexioSymbol.search, '没有符合筛选的条目', '试试其他筛选条件'),
        item: (item, remove) => _Entry(
          key: ObjectKey(item),
          item: item,
          roadmap: roadmap,
          client: widget.client,
          remove: remove,
        ),
      ),
    );
  }
}

String _moment(String input, {bool day = false}) {
  final dt = DateTime.tryParse(input)?.toLocal();
  if (dt == null) return limited(input, 10);
  final date = '${digits(dt.month)}-${digits(dt.day)}';
  return day ? date : '$date ${digits(dt.hour)}:${digits(dt.minute)}';
}

class _Entry extends StatefulWidget {
  const _Entry({
    super.key,
    required this.item,
    required this.roadmap,
    required this.client,
    required this.remove,
  });
  final FeedbackItem item;
  final bool roadmap;
  final FeedbackClient client;
  final VoidCallback remove;
  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  bool deleting = false, expanded = false;

  Future<void> delete() async {
    if (!await confirm(
          context,
          '删除这条反馈？',
          '删除后不可恢复，开发进度里的这条也会一起移除。',
          ok: '删除',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    setState(() => deleting = true);
    try {
      await widget.client.delete(widget.item);
      if (mounted) widget.remove();
    } on Exception {
      if (mounted) {
        setState(() => deleting = false);
        context.toast('删除失败');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final roadmap = widget.roadmap;
    final sub = TextStyle(fontSize: 14, color: context.actionColor);
    final label = TextStyle(fontSize: 14, color: context.summaryColor);
    final version = item.version.isEmpty
        ? ''
        : context.fmt('版本 %s', [item.version]);
    final stamp = roadmap
        ? [
            version,
            _moment(item.updated, day: true),
          ].where((s) => s.isNotEmpty).join(' ')
        : _moment(item.created);
    final bar = Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _Progress(item),
    );
    final canExpand =
        item.timeline.isNotEmpty ||
        item.content.isNotEmpty ||
        item.summary.isNotEmpty;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(child: Text(context.tr(item.kind.label), style: label)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                stamp,
                style: label.copyWith(fontSize: roadmap ? 14 : 12),
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          item.title.isEmpty ? context.tr('（无标题）') : item.title,
          style: heading.copyWith(fontWeight: FontWeight.w500),
          maxLines: expanded ? null : 2,
          overflow: expanded ? null : TextOverflow.ellipsis,
        ),
        for (final text in [
          if (!roadmap && item.content != item.title) item.content,
          if (roadmap || item.summary != item.content) item.summary,
        ])
          if (text.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              text,
              style: sub,
              maxLines: expanded ? null : 3,
              overflow: expanded ? null : TextOverflow.ellipsis,
            ),
          ],
        if (!roadmap) bar,
        if (item.note.trim().isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.accent.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('官方回复'),
                  style: TextStyle(
                    color: context.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(item.note, style: sub),
              ],
            ),
          ),
        if (roadmap) bar,
        if (!roadmap && version.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(version, style: label.copyWith(fontSize: 13)),
        ],
        if (expanded)
          for (final event in item.timeline) ...[
            gap,
            Text(
              [
                _moment(event.str('at')),
                context.tr(item.label(event.str('status'))),
                event.str('version'),
              ].where((s) => s.isNotEmpty).join(' '),
              style: label,
            ),
            if (event.str('note').isNotEmpty)
              Text(event.str('note'), style: sub),
          ],
      ],
    );
    return NexioCard(
      padding: const EdgeInsets.all(16),
      children: [
        if (canExpand)
          Semantics(
            expanded: expanded,
            child: NexioPress(
              onTap: () => setState(() => expanded = !expanded),
              child: resizeContent(
                context,
                alignment: Alignment.topCenter,
                child: details,
              ),
            ),
          )
        else
          details,
        if (!roadmap && item.status == 'pending') ...[
          gap,
          Align(
            alignment: Alignment.centerRight,
            child: NexioPress(
              onTap: context.withHaptic(Haptic.tap, deleting ? null : delete),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: context.dark
                      ? const Color(0xff363636)
                      : const Color(0xfff0f0f0),
                ),
                child: Text(
                  context.tr('删除'),
                  style: const TextStyle(
                    color: Color(0xfff44336),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.item);
  final FeedbackItem item;
  static const _light = [
    0xff8c8c92,
    0xff3d7de0,
    0xffe08919,
    0xff7559e8,
    0xff2e9c52,
  ];
  static const _dark = [
    0xff9a9aa0,
    0xff7eb0ff,
    0xffffb454,
    0xffb3a1ff,
    0xff5acb78,
  ];
  @override
  Widget build(BuildContext context) {
    final stage = FeedbackItem.stage(item.status);
    final label = context.tr(item.label(item.status));
    if (stage < 0) {
      return Text(
        context.fmt('已结束 %s', [label]),
        style: TextStyle(fontSize: 14, color: context.summaryColor),
      );
    }
    final color = Color((context.dark ? _dark : _light)[stage]);
    final track = context.ink.withValues(alpha: .08);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return LayoutBuilder(
      builder: (c, box) => Row(
        children: [
          Expanded(
            child: Row(
              spacing: 4,
              children: [
                for (int i = 0; i < 5; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: duration,
                      height: 4,
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: i <= stage ? color : track,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * .62),
            child: AnimatedDefaultTextStyle(
              duration: duration,
              style: TextStyle(fontSize: 14, color: color),
              child: Text(label),
            ),
          ),
        ],
      ),
    );
  }
}
