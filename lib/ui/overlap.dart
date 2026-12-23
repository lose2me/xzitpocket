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
    final hours = context.read.style.flag('timeline');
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
    if (hours || lessons.isEmpty) {
      for (int i = (start + 59) ~/ 60 * 60; i < end; i += 60) {
        marks.add(i);
        labels.add((y(i), hm(i), '', ''));
      }
      if (labels.isEmpty) labels.add((y(start), hm(start), '', ''));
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
                                top: center - 23 * scale,
                                height: 46 * scale,
                                width: axis,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    children: [
                                      Text(
                                        label,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: hours ? 11 : 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      if (a.isNotEmpty)
                                        Text(
                                          a,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 10,
                                          ),
                                        ),
                                      if (z.isNotEmpty)
                                        Text(
                                          z,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 10,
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
                                              child: NexioMorphTransition(
                                                animation: route,
                                                index: i,
                                                count: entries.length,
                                                containColor: context.card,
                                                anchor: anchor,
                                                targetRadius: 16,
                                                child: RepaintBoundary(
                                                  key: cards[entries[i]],
                                                  child: _SpreadCard(
                                                    entries[i],
                                                    onOpen,
                                                  ),
                                                ),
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
}

class _SpreadCard extends StatelessWidget {
  const _SpreadCard(this.event, this.onTap);
  final Occurrence event;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final e = event;
    final tint =
        systemCourseColors(context, e.course)?.tint ?? e.tintOf(context);
    final ink = Color.lerp(
      tint,
      context.dark ? Colors.white : Colors.black,
      context.dark ? .31 : .10,
    )!;
    final badge = e.course?.custom != null || e.agenda != null;
    Widget time(int minutes) => DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          hm(minutes),
          style: TextStyle(
            color: ink,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return NexioPress(
      onTap: onTap,
      label: '${e.title} ${context.timeSpan(e.span)}',
      child: Material(
        color: context.card,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (c, b) {
            final h = b.maxHeight;
            final scale = MediaQuery.textScalerOf(c).scale(14) / 14;
            final roomy = h >= 110 * scale;
            final extra = badge && roomy;
            return Stack(
              alignment: Alignment.center,
              children: [
                if (e.agenda?.exam == false)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    width: 3,
                    child: ColoredBox(color: tint),
                  ),
                if (extra) ...[
                  Positioned(top: 5, child: time(e.span.start)),
                  Positioned(bottom: 5, child: time(e.span.end)),
                ],
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: extra ? 25 * scale : 2,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: math.max(1, b.maxWidth - 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (e.agenda?.exam == true)
                            ExamTicket(tint: tint, compact: true),
                          Text(
                            e.title,
                            textAlign: TextAlign.center,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                          if (e.room.isNotEmpty && h >= 52 * scale)
                            Text(
                              '@${e.room}',
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: ink),
                            ),
                          if (e.teacher.isNotEmpty && h >= 70 * scale)
                            Text(
                              e.teacher,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: ink),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
