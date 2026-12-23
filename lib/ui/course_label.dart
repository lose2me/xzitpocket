import 'dart:math' as math;
import '../domain/grid.dart';
import 'kit.dart';
import 'agenda_marks.dart';

/// Measure the subject first, after reserving one full line for each visible
/// detail. Remaining lines are shared between the room and teacher.
class CourseLabel extends StatelessWidget {
  const CourseLabel({
    super.key,
    required this.block,
    required this.style,
    required this.foreground,
    required this.tint,
    this.textScale = 1,
    this.floating = false,
  });

  final Block block;
  final Json style;
  final Color foreground, tint;
  final bool floating;
  final double textScale;

  Widget _badge(BuildContext context, String text, {bool count = false}) {
    final accented = count || block.first.adjusted && !block.muted;
    final useTheme = context.model.prefs.flag('monet');
    final ink = context.dark ? Colors.white : Colors.black;
    final circle = !count && text.length == 1;
    final size = textScale > 1 ? 15.0 : 14.0;
    return Container(
      width: circle ? size : null,
      height: count ? 11 : size,
      padding: circle ? null : const EdgeInsets.symmetric(horizontal: 3.5),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: accented
            ? tint.withValues(alpha: .32)
            : ink.withValues(alpha: context.dark ? .1 : .08),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: !accented
                ? ink.withValues(alpha: .4)
                : useTheme
                ? foreground
                : Colors.white.withValues(alpha: context.dark ? .8 : 1),
            fontSize: 9,
            height: 1.1,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entry = block.first;
    final seat = entry.seatOf(context);
    final details = [
      if (style.flag('room', true) && entry.room.isNotEmpty) '@${entry.room}',
      if (seat.isNotEmpty)
        seat
      else if (entry.agenda != null && entry.note.isNotEmpty)
        entry.note
      else if (style.flag('teacher', true) && entry.teacher.isNotEmpty)
        entry.teacher,
    ];
    final alignment = const [
      Alignment.center,
      Alignment.topLeft,
      Alignment.topCenter,
      Alignment.centerLeft,
    ][style.integer('align').clamp(0, 3)];
    final align = alignment.x < 0 ? TextAlign.left : TextAlign.center;
    final scale = style.real('fontScale', 1).clamp(.5, 2.0) * textScale;
    final scaler = MediaQuery.textScalerOf(context);
    final nameSize = 12.7 * scale, infoSize = 11 * scale;
    final nameHeight = (scaler.scale(nameSize) * 14.2 / 12.7)
        .roundToDouble()
        .clamp(1.0, double.infinity);
    final infoHeight = (scaler.scale(infoSize) * 12 / 11).roundToDouble().clamp(
      1.0,
      double.infinity,
    );
    final titleStyle = TextStyle(
      fontSize: nameSize,
      height: 14.2 / 12.7,
      color: foreground,
      fontWeight: FontWeight.w600,
    );
    final infoStyle = TextStyle(
      fontSize: infoSize,
      height: 12 / 11,
      color: foreground,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final hasTime =
            !floating &&
            (style.flag('timeline') ||
                entry.course?.custom != null ||
                entry.agenda != null);
        final exam = entry.agenda?.exam == true;
        // A narrow card loses the time capsules before it loses the exam
        // ticket or the first line of each visible location and note.
        final needed =
            nameHeight + (exam ? 16 : details.length * (infoHeight + 2));
        final multiple = block.activeCount > 1;
        final marked = entry.cancelled || entry.adjusted;
        final edge = textScale > 1 ? 5.0 : 4.0;
        final endMark = multiple || block.alternatives;
        final showTime =
            hasTime &&
            box.maxHeight >= needed + 34 &&
            box.maxWidth >= (marked || endMark ? 68 : 31);
        final showExam = exam && box.maxHeight >= nameHeight + 18;
        final inline = exam && !showExam && box.maxWidth >= 46 + 3 * nameSize;
        final gap = showTime
            ? 17.0
            : showExam
            ? 1.0
            : 6.0;
        final top = (marked && !showTime ? 18.0 : gap) + (showExam ? 16.0 : 0);
        final bottom = endMark && !showTime ? 15.0 : gap;
        final tight = box.maxHeight < top + bottom + nameHeight;
        final inset = exam && box.maxWidth < 64 ? 2.0 : 4.0;
        final space = box.maxHeight - (tight ? 0 : top + bottom);
        final width = math.max(1.0, box.maxWidth - 2 * inset);
        final count = ((space - nameHeight) / (infoHeight + 2)).floor().clamp(
          0,
          details.length,
        );
        final maxTitle = math.max(
          1,
          ((space - count * (infoHeight + 2)) / nameHeight).floor(),
        );
        int infoMax = 1;
        if (count > 0 && maxTitle > 1) {
          final painter = TextPainter(
            text: TextSpan(
              text: entry.title,
              style: DefaultTextStyle.of(context).style.merge(titleStyle),
            ),
            textDirection: Directionality.of(context),
            textAlign: align,
            maxLines: maxTitle,
            textScaler: scaler,
            ellipsis: '…',
            locale: Localizations.maybeLocaleOf(context),
          )..layout(maxWidth: width);
          final used = painter.computeLineMetrics().length.clamp(1, maxTitle);
          painter.dispose();
          infoMax = math.max(
            1,
            ((space - used * nameHeight - count * 2) / (count * infoHeight))
                .floor(),
          );
        }
        Widget capsule(String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: foreground.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(fontSize: 8, height: 1.2, color: foreground),
            textScaler: TextScaler.noScaling,
          ),
        );
        final title = Text(
          entry.title,
          style: titleStyle,
          textAlign: align,
          maxLines: maxTitle,
          overflow: TextOverflow.ellipsis,
        );
        Widget info(String value) {
          final text = Text(
            value,
            style: infoStyle,
            textAlign: align,
            maxLines: infoMax,
            overflow: TextOverflow.ellipsis,
          );
          // A four-digit seat number must survive a seven-column phone grid.
          return exam && infoMax == 1 && value.length <= 8
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: alignment,
                  child: text,
                )
              : text;
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                inset,
                tight ? 0 : top,
                inset,
                tight ? 0 : bottom,
              ),
              child: Align(
                alignment: alignment,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: alignment,
                  child: SizedBox(
                    width: width,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (inline)
                          Row(
                            children: [
                              ExamTicket(
                                tint: entry.tintOf(context),
                                compact: true,
                              ),
                              const SizedBox(width: 4),
                              Expanded(child: title),
                            ],
                          )
                        else
                          title,
                        for (final value in details.take(count)) ...[
                          const SizedBox(height: 2),
                          info(value),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (showTime) ...[
              Positioned(
                top: edge,
                left: 2,
                right: 2,
                child: Center(child: capsule(hm(entry.span.start))),
              ),
              Positioned(
                bottom: edge,
                left: 2,
                right: 2,
                child: Center(child: capsule(hm(entry.span.end))),
              ),
            ],
            if (showExam)
              Positioned(
                top: showTime ? 18 : 1,
                left: 2,
                right: 2,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ExamTicket(
                      tint: entry.tintOf(context),
                      compact: true,
                    ),
                  ),
                ),
              ),
            if (endMark)
              PositionedDirectional(
                end: edge,
                bottom: edge,
                child: multiple
                    ? _badge(context, '${block.activeCount}', count: true)
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: foreground,
                        ),
                        child: const SizedBox.square(dimension: 8),
                      ),
              ),
            if (marked)
              PositionedDirectional(
                end: edge,
                top: edge,
                child: _badge(context, context.tr(entry.cancelled ? '假' : '调')),
              ),
          ],
        );
      },
    );
  }
}
