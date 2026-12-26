part of 'details.dart';

/// Place each conflicting event on a separate track. The time labels stay
/// attached to the left edge while the courses can be panned horizontally.
class _Spread extends StatelessWidget {
  const _Spread({
    required this.entries,
    required this.cards,
    required this.anchor,
    required this.route,
    required this.bottom,
    required this.onOpen,
  });
  final List<Occurrence> entries;
  final Map<Occurrence, GlobalKey> cards;
  final Rect? anchor;
  final Animation<double> route;
  final double bottom;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final day = entries.first.date;
    final pad = media.padding;
    final start = entries.map((e) => e.span.start).reduce(math.min);
    final end = entries.map((e) => e.span.end).reduce(math.max);
    final schedule = context.read.schedule;
    final style = visibleScheduleStyle(context, context.model.style);
    final hours = style.flag('timeline');
    final lessons = schedule
        .lessonsOn(day)
        .where((l) => l.span.end > start && l.span.start < end)
        .toList();
    final scale = (media.textScaler.scale(14) / 14).clamp(1.0, 2.0);
    final marks = <int>{start, end};
    final labels = <(double, String, String, String)>[];
    final pixelsPerMinute =
        math.max(100 / 45, math.min(8.0, 80 / (end - start))) * scale;
    double y(int minute) => (minute - start) * pixelsPerMinute;
    if (hours) {
      for (int i = (start + 59) ~/ 60 * 60; i <= end; i += 60) {
        marks.add(i);
        labels.add((y(i), hm(i), '', ''));
      }
    } else {
      for (final lesson in lessons) {
        final span = lesson.span;
        final a = math.max(start, span.start), b = math.min(end, span.end);
        marks.addAll([a, b]);
        if (y(b) - y(a) >= 36 * scale) {
          labels.add((
            (y(a) + y(b)) / 2,
            lesson.label,
            hm(span.start),
            hm(span.end),
          ));
        }
      }
    }
    const names = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final title = context.tr(names[day.weekday - 1]);
    final tablet = media.size.width >= 680;
    final axis = 36 * scale;
    final height = y(end);
    final reserve = pad.top + 32;
    final backdrop = Colors.white.withValues(alpha: context.dark ? .10 : .16);
    return Padding(
      padding: EdgeInsets.only(left: pad.left, right: pad.right),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: LayoutBuilder(
            builder: (c, b) {
              final available = b.maxWidth - 18 - 16 - axis - 10;
              final width = math.max(
                (available - (entries.length - 1) * 10) / entries.length,
                (tablet ? 120 : 84) * scale,
              );
              return SingleChildScrollView(
                physics: bounce,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: b.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: reserve),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              c.fmt('%d门重叠课程', [entries.length]),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: height,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final minute in marks)
                              Positioned(
                                left: 18,
                                right: 0,
                                top: y(minute) - .3,
                                child: ColoredBox(
                                  color: backdrop,
                                  child: const SizedBox(height: .6),
                                ),
                              ),
                            for (final (center, label, a, z) in labels)
                              Positioned(
                                left: 18,
                                top: hours ? center + 1 : center - 23 * scale,
                                height: (hours ? 17 : 46) * scale,
                                width: axis,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    children: [
                                      Text(
                                        label,
                                        style: TextStyle(
                                          color: hours
                                              ? const Color(0x9effffff)
                                              : const Color(0xf0ffffff),
                                          fontSize: hours ? 13 : 15,
                                          fontWeight: hours
                                              ? FontWeight.normal
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      if (a.isNotEmpty)
                                        Text(
                                          a,
                                          style: const TextStyle(
                                            color: Color(0x9effffff),
                                            fontSize: 11,
                                          ),
                                        ),
                                      if (z.isNotEmpty)
                                        Text(
                                          z,
                                          style: const TextStyle(
                                            color: Color(0x9effffff),
                                            fontSize: 11,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            Positioned.fill(
                              left: 18 + axis + 10,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: bounce,
                                padding: const EdgeInsets.only(right: 16),
                                child: Row(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < entries.length;
                                      i++
                                    ) ...[
                                      if (i > 0) const SizedBox(width: 10),
                                      SizedBox(
                                        width: width,
                                        height: height,
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              top: y(entries[i].span.start),
                                              height: math.max(
                                                1.0,
                                                y(entries[i].span.end) -
                                                    y(entries[i].span.start),
                                              ),
                                              child: _spreadCard(
                                                context,
                                                style,
                                                i,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: bottom),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _spreadCard(BuildContext context, Json style, int index) {
    final item = entries[index];
    final paint = ScheduleCardPaint.expanded(context, item, style);
    Widget content = _SpreadLabel(item, paint.ink, courseAlignment(style));
    if (item.agenda?.exam == false) {
      content = AgendaStripe(color: paint.tint, width: 2, child: content);
    }
    return NexioMorphTransition(
      animation: route,
      index: index,
      count: entries.length,
      containColor: paint.surface,
      anchor: anchor,
      targetRadius: 16,
      child: RepaintBoundary(
        key: cards[item],
        child: NexioPress(
          onTap: onOpen,
          label: '${item.title} ${context.timeSpan(item.span)}',
          child: paint.wrap(style, 16, content),
        ),
      ),
    );
  }
}

class _SpreadLabel extends StatelessWidget {
  const _SpreadLabel(this.item, this.ink, this.alignment);
  final Occurrence item;
  final Color ink;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final exam = item.agenda?.exam == true;
    final left = alignment.x < 0;
    final seat = item.seatOf(context);
    final info = [
      if (item.room.isNotEmpty) '@${item.room}',
      if (seat.isNotEmpty) seat else if (item.teacher.isNotEmpty) item.teacher,
    ];
    Widget time(String value) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        value,
        maxLines: 1,
        style: TextStyle(color: ink, fontSize: 12),
      ),
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final span = item.span;
    final badges = item.course?.custom != null || item.agenda != null;
    return LayoutBuilder(
      builder: (context, box) {
        final h = box.maxHeight / scale;
        final extra = badges && h >= 94;
        final align = left ? TextAlign.left : TextAlign.center;
        final padding = extra
            ? 24 * scale
            : h > 52
            ? 8.0
            : 0.0;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (extra) ...[
              Positioned(top: 5, child: time(hm(span.start))),
              Positioned(
                bottom: 5,
                child: time(
                  span.overnight
                      ? context.fmt('次日%s', [hm(span.end)])
                      : hm(span.end),
                ),
              ),
            ],
            Positioned.fill(
              left: 8,
              right: 8,
              top: padding,
              bottom: padding,
              child: FittedBox(
                alignment: alignment,
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: box.maxWidth - 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: left
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      if (exam) ...[
                        ExamTicket(tint: ink, compact: true),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        item.title,
                        textAlign: align,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: ink,
                        ),
                      ),
                      if (h >= 52)
                        for (final value in info) ...[
                          const SizedBox(height: 4),
                          Text(
                            value,
                            textAlign: align,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: ink.withValues(alpha: .82),
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
