part of 'semester_preview.dart';

typedef _RowSpan = ({double top, double bottom});

class _EmptyCells extends CustomPainter {
  const _EmptyCells(this.gutter, this.rows, this.color);
  final double gutter;
  final List<_RowSpan> rows;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final column = (size.width - gutter) / 7;
    final paint = Paint()..color = color;
    for (final row in rows) {
      final cell = RRect.fromLTRBR(
        gutter + 2,
        row.top + 2,
        gutter + column - 2,
        row.bottom - 2,
        const Radius.circular(10),
      );
      for (int day = 0; day < 7; day++) {
        canvas.drawRRect(cell.shift(Offset(day * column, 0)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_EmptyCells old) =>
      gutter != old.gutter || color != old.color || !listEquals(rows, old.rows);
}

class _Grid extends StatelessWidget {
  const _Grid(this.semester, {required this.width, required this.scale});
  final Semester semester;
  final double width, scale;
  static double minimumWidth(Semester semester, double scale) =>
      20 * scale + 7 * semester.maxLanes * (40 * scale + 4);

  @override
  Widget build(BuildContext context) {
    final gutter = 20 * scale;
    final column = (width - gutter) / 7;
    final label = 28 * scale;
    final rows = <_RowSpan>[];
    double offset = label;
    final elements = <Widget>[];
    for (int day = 0; day < 7; day++) {
      elements.add(
        Positioned(
          left: gutter + day * column,
          width: column,
          top: 0,
          height: label,
          child: Center(
            child: Text(
              context.weekday(day + 1, short: true),
              style: TextStyle(fontSize: 12, color: context.secondary),
            ),
          ),
        ),
      );
    }
    for (final (i, section) in semester.sections.indexed) {
      if (semester.breaks.contains(i)) offset += 16;
      final rowHeight =
          (section == null
              ? 100
              : semester.timedRows.contains(i)
              ? 84
              : 60) *
          scale;
      rows.add((top: offset, bottom: offset + rowHeight));
      elements.add(
        Positioned(
          left: 0,
          width: gutter,
          top: offset,
          height: rowHeight,
          child: Center(
            child: section == null
                ? NexioIcon(
                    NexioSymbol.alarm,
                    size: 14 * scale,
                    color: context.secondary,
                  )
                : Text(
                    '$section',
                    style: TextStyle(fontSize: 11, color: context.secondary),
                  ),
          ),
        ),
      );
      offset += rowHeight;
    }
    for (final (day, lanes) in semester.days.indexed) {
      for (final lane in lanes) {
        final cell = column / lane.count;
        final top = rows[lane.start - 1].top;
        elements.add(
          Positioned(
            left: gutter + day * column + cell * lane.index + 2,
            top: top + 2,
            width: cell - 4,
            height: rows[lane.end - 2].bottom - top - 4,
            child: _CourseChip(lane.item),
          ),
        );
      }
    }
    return SizedBox(
      width: width,
      height: offset,
      child: CustomPaint(
        painter: _EmptyCells(
          gutter,
          rows,
          context.ink.withValues(alpha: context.dark ? .06 : .025),
        ),
        child: Stack(children: elements),
      ),
    );
  }
}

/// Preserve the course hue on pastel surfaces when the original ink does
/// not have enough contrast for a compact schedule label.
Color previewInk(Color color, Color surface) {
  final bg = surface.computeLuminance() + .05;
  final fallback = readableCourseText(color, surface);
  if (color == fallback) return color;
  var low = 0.0, high = 1.0;
  for (int i = 0; i < 9; i++) {
    final blend = (low + high) / 2;
    final ink = Color.lerp(color, fallback, blend)!.computeLuminance() + .05;
    if (ink / bg >= 4.5 || bg / ink >= 4.5) {
      high = blend;
    } else {
      low = blend;
    }
  }
  return Color.lerp(color, fallback, high)!;
}

class _CourseChip extends StatelessWidget {
  const _CourseChip(this.course);
  final Course course;
  @override
  Widget build(BuildContext context) {
    final colors = systemCourseColors(context, course);
    final tint = colors?.tint ?? Color(course.color);
    final background = Color.alphaBlend(
      tint.withValues(alpha: context.dark ? .15 : .12),
      context.bg,
    );
    final ink = previewInk(colors?.text ?? tint, background);
    final weeks = context.weeks(course.weeks);
    final title = course.name.isEmpty ? context.tr('特殊课程') : course.name;
    final detailsText = [
      if (course.room.isNotEmpty) '@${course.room}',
      if (weeks.isNotEmpty) weeks,
    ];
    void details() {
      sheet(
        context,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(title, literal: true),
            Text(
              context.courseTimes(course, twoLines: true),
              textAlign: TextAlign.center,
            ),
            if (course.room.isNotEmpty || course.teacher.isNotEmpty) ...[
              smallGap,
              Text(
                [
                  course.room,
                  course.teacher,
                ].where((s) => s.isNotEmpty).join(' '),
              ),
            ],
            gap,
            NexioButton(
              context.tr('关闭'),
              primary: false,
              onPressed: () => Navigator.maybePop(context),
            ),
          ],
        ),
      );
    }

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: details,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: LayoutBuilder(
            builder: (context, box) {
              final scaler = CourseLines.scaler(context, box.maxWidth, 13);
              final titleStyle = TextStyle(
                fontSize: 13,
                height: 17 / 13,
                fontWeight: FontWeight.w500,
                color: ink,
              );
              final infoStyle = TextStyle(
                fontSize: 11,
                height: 14 / 11,
                color: ink,
              );
              final time = course.custom;
              final split =
                  time != null &&
                  box.maxWidth < scaler.scale(10) * (time.overnight ? 11 : 7);
              final timeHeight = time == null
                  ? 0.0
                  : scaler.scale(10) * 1.2 * (split ? 2 : 1);
              final lines = CourseLines.measure(
                context,
                title: title,
                style: titleStyle,
                textScaler: scaler,
                width: box.maxWidth,
                height: box.maxHeight - timeHeight,
                titleHeight: scaler.scale(13) * 17 / 13,
                infoHeight: scaler.scale(11) * 14 / 11,
                details: detailsText.length,
              );
              final counts = List.generate(lines.count, lines.detail);
              // A short week range can give its unused lines to the room.
              if (counts.length == 2 &&
                  counts.last > 1 &&
                  TextPainter.computeWidth(
                        text: TextSpan(
                          text: weeks,
                          style: DefaultTextStyle.of(
                            context,
                          ).style.merge(infoStyle),
                        ),
                        textDirection: Directionality.of(context),
                        textScaler: scaler,
                        locale: Localizations.maybeLocaleOf(context),
                      ) <=
                      box.maxWidth / .8) {
                counts.first += counts.last - 1;
                counts.last = 1;
              }

              Widget detail(int i) {
                final rows = counts[i];
                final text = Text(
                  detailsText[i],
                  textAlign: TextAlign.center,
                  maxLines: rows,
                  overflow: TextOverflow.ellipsis,
                  style: infoStyle,
                  textScaler: scaler,
                );
                if (rows > 1) return text;
                // Keep short room numbers intact. Bound the scale to 80%
                // so a long room or week list can never shrink to a dot.
                return Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth / .8),
                      child: text,
                    ),
                  ),
                );
              }

              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: lines.title,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                          textScaler: scaler,
                        ),
                        if (time != null)
                          _PreviewTime(
                            time,
                            split: split,
                            ink: ink,
                            scaler: scaler,
                          ),
                        for (int i = 0; i < lines.count; i++) detail(i),
                      ],
                    ),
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

class _PreviewTime extends StatelessWidget {
  const _PreviewTime(
    this.time, {
    required this.split,
    required this.ink,
    required this.scaler,
  });
  final Span time;
  final bool split;
  final Color ink;
  final TextScaler scaler;

  @override
  Widget build(BuildContext context) {
    final end = time.overnight
        ? context.fmt('次日%s', [hm(time.end)])
        : hm(time.end);
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          split ? '${hm(time.start)}\n$end' : context.timeSpan(time),
          textAlign: TextAlign.center,
          textScaler: scaler,
          style: TextStyle(fontSize: 10, height: 1.2, color: ink),
        ),
      ),
    );
  }
}
