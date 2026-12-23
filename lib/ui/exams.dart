import '../domain/exams.dart';
import '../domain/grid.dart';
import 'editor.dart';
import 'kit.dart';
import 'minute_timer.dart';

class ExamSchedule extends StatefulWidget {
  const ExamSchedule({super.key});

  @override
  State<ExamSchedule> createState() => _ExamScheduleState();
}

class _ExamScheduleState extends State<ExamSchedule> {
  late final timer = MinuteTimer(context.read.clock, refresh);
  late final AppLifecycleListener lifecycle;

  void refresh() => setState(() {});
  @override
  void initState() {
    super.initState();
    timer.start();
    lifecycle = AppLifecycleListener(
      onPause: timer.stop,
      onResume: () {
        timer.start();
        refresh();
      },
    );
  }

  @override
  void dispose() {
    lifecycle.dispose();
    timer.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final now = model.clock();
    final term = examTerm(now);
    final slots = ExamSlot.schedule(model.library.agenda, now);
    void add() => editEntry(
      context,
      Slot(now.date, span: const Span(540, 600)),
      kind: EntryKind.exam,
    );
    return PageShell(
      '考试安排',
      actions: [PageAction(NexioSymbol.add, '添加考试', add)],
      contentSliver: slots.isEmpty
          ? null
          : SliverList.builder(
              itemCount: slots.length,
              itemBuilder: (context, index) {
                final slot = slots[index];
                final prev = index > 0 ? slots[index - 1] : null;
                final startOfTerm = prev?.term != slot.term;
                final String? label;
                if (slot.term != term) {
                  label = startOfTerm
                      ? context.fmt('%d-%d 第%d学期', [
                          slot.term.year,
                          slot.term.year + 1,
                          slot.term.semester,
                        ])
                      : null;
                } else if (prev?.status != slot.status) {
                  label = switch (slot.status) {
                    ExamStatus.upcoming => context.tr('待考'),
                    ExamStatus.ended => context.tr('已结束'),
                    ExamStatus.ongoing => null,
                  };
                } else {
                  label = null;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (index > 0 && startOfTerm) const Divider(height: 24),
                    if (label != null) NexioSection(label),
                    _ExamRow(slot, now),
                    gap,
                  ],
                );
              },
            ),
      children: [
        if (slots.isEmpty) ...[
          const SizedBox(height: 42),
          Center(child: Text(context.tr('还没有考试安排'), style: heading)),
          gap,
          Center(child: NexioButton(context.tr('添加第一场考试'), onPressed: add)),
        ],
      ],
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow(this.slot, this.now);
  final ExamSlot slot;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final item = slot.item;
    final active = slot.status == ExamStatus.ongoing;
    final date = item.date.year == now.year
        ? context.dayLabel(item.date)
        : item.date.iso;
    final place = [
      if (item.room.isNotEmpty) item.room,
      if (item.seat?.isNotEmpty == true) context.fmt('座位 %s', [item.seat!]),
    ].join(' ');
    return Semantics(
      value: active ? context.tr('正在考试') : null,
      child: NexioPress(
        onTap: () => editEntry(context, Slot(item.date), agenda: item),
        child: Material(
          color: context.card,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(22),
            side: active
                ? BorderSide(color: context.accent, width: 2)
                : BorderSide.none,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$date ${hm(item.span.start)}–${hm(item.span.end)}',
                        style: TextStyle(
                          color: slot.status == ExamStatus.ended
                              ? context.secondary
                              : context.accent,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.title,
                        style: heading,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (place.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          place,
                          style: TextStyle(
                            color: context.secondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                gap,
                NexioIcon(
                  NexioSymbol.chevronForward,
                  size: 18,
                  label: context.tr('编辑考试'),
                  color: context.secondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
