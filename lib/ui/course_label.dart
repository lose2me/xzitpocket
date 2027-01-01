import 'dart:math' as math;
import '../domain/grid.dart';
import 'kit.dart';
import 'agenda_marks.dart';
import 'app_theme.dart';
import 'course_lines.dart';

Alignment courseAlignment(Json style) => const [
  Alignment.center,
  Alignment.topLeft,
  Alignment.topCenter,
  Alignment.centerLeft,
][style.integer('align').clamp(0, 3)];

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

  static final _roomCode = RegExp(r'^@[a-zA-Z0-9-]{1,4}$');

  final Block block;
  final Json style;
  final Color foreground, tint;
  final bool floating;
  final double textScale;

  Widget _badge(BuildContext context, String text, {bool count = false}) {
    final accented = count || block.first.adjusted && !block.muted;
    final ink = context.dark ? Colors.white : Colors.black;
    final Color fill, label;
    if (MediaQuery.highContrastOf(context)) {
      fill = (accented ? tint : ink).withValues(alpha: 1);
      label = readableCourseText(Colors.white, fill);
    } else if (accented) {
      fill = tint.withValues(alpha: .32);
      label = context.model.prefs.flag('monet')
          ? foreground
          : Colors.white.withValues(alpha: context.dark ? .8 : 1);
    } else {
      fill = ink.withValues(alpha: context.dark ? .1 : .08);
      label = ink.withValues(alpha: .4);
    }
    final circle = !count && text.length == 1;
    final size = textScale > 1 ? 15.0 : 14.0;
    return Container(
      width: circle ? size : null,
      height: count ? 11 : size,
      padding: circle ? null : const EdgeInsets.symmetric(horizontal: 3.5),
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: fill),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: label,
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
    final alignment = courseAlignment(style);
    final align = alignment.x < 0 ? TextAlign.left : TextAlign.center;
    final scale = style.real('fontScale', 1).clamp(.5, 2.0) * textScale;
    final nameSize = 12.7 * scale, infoSize = 11 * scale;
    // The requested line height sets the baseline spacing. Preserve the
    // first ascent and last descent, including tall CJK glyphs.
    const textHeight = TextHeightBehavior(
      applyHeightToFirstAscent: false,
      applyHeightToLastDescent: false,
    );
    final titleStyle = TextStyle(
      fontSize: nameSize,
      height: 14.2 / 12.7,
      color: foreground,
      fontWeight: FontWeight.bold,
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
        final inset = exam && box.maxWidth < 64 ? 2.0 : 4.0;
        final width = math.max(1.0, box.maxWidth - 2 * inset);
        final scaler = CourseLines.scaler(context, width, nameSize);
        final nameHeight = scaler.scale(nameSize) * 14.2 / 12.7;
        final infoHeight = scaler.scale(infoSize) * 12 / 11;
        // A narrow card loses the time capsules before it loses the exam
        // ticket or the first line of each visible location and note.
        final needed =
            nameHeight + (exam ? 16 : details.length * (infoHeight + 2));
        final multiple = block.activeCount > 1;
        final marked = !floating && (entry.cancelled || entry.adjusted);
        final edge = textScale > 1 ? 5.0 : 4.0;
        final endMark = !floating && (multiple || block.alternatives);
        final capsuleInset = edge + 2 + (8 * 1.2).round() + (exam ? 1 : 2);
        final showTime =
            hasTime &&
            box.maxHeight >= needed + 2 * capsuleInset &&
            box.maxWidth >= (marked || endMark ? 68 : 31);
        final gap = showTime
            ? capsuleInset
            : exam
            ? 1.0
            : 6.0;
        final top = marked && !showTime ? 18.0 : gap;
        final bottom = endMark && !showTime ? 15.0 : gap;
        final tight = box.maxHeight < top + bottom + nameHeight;
        final height = box.maxHeight - (tight ? 0 : top + bottom);
        final ticketGap = showTime ? 2.0 : 1.0;
        final showExam =
            exam && width >= 30 && height >= nameHeight + 14 + ticketGap;
        final inline =
            exam &&
            !showExam &&
            height >= 14 &&
            width >= 46 + 3 * scaler.scale(nameSize);
        final space = height - (showExam ? 14 + ticketGap : 0);
        final lines = CourseLines.measure(
          context,
          title: entry.title,
          style: titleStyle,
          textScaler: scaler,
          width: width,
          height: space,
          titleHeight: nameHeight,
          infoHeight: infoHeight,
          details: details.length,
          gap: 2,
        );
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
          textScaler: scaler,
          textHeightBehavior: textHeight,
          textAlign: align,
          maxLines: lines.title,
          overflow: TextOverflow.ellipsis,
        );
        // Prioritize the seat over the room when only one line remains
        // below an overlapping lesson.
        final exposedSeat =
            seat.isNotEmpty && block.visibleHeight < block.height / 2;
        Widget info(int index) {
          final value = exposedSeat && lines.count == 1 ? seat : details[index];
          final infoMax = lines.detail(index);
          final text = Text(
            value,
            style: infoStyle,
            textScaler: scaler,
            textHeightBehavior: textHeight,
            textAlign: align,
            maxLines: infoMax,
            overflow: TextOverflow.ellipsis,
          );
          // Room codes and exam seats should not lose an isolated final digit.
          final shortSeat = value == seat && seat.length <= 8;
          final label = shortSeat || _roomCode.hasMatch(value)
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: alignment,
                  child: text,
                )
              : text;
          if (!exposedSeat || !shortSeat) return label;
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(9, block.visibleHeight - bottom - 1),
            ),
            child: label,
          );
        }

        // Keep the seat just above the end time when an earlier class
        // covers the middle of the exam. The card keeps its full height.
        final contentAlignment = exposedSeat
            ? Alignment(alignment.x, 1)
            : alignment;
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
                alignment: contentAlignment,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: alignment,
                  child: SizedBox(
                    width: width,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showExam) ...[
                          Align(
                            alignment: alignment,
                            child: ExamTicket(tint: tint, compact: true),
                          ),
                          SizedBox(height: ticketGap),
                        ],
                        if (inline)
                          Row(
                            children: [
                              ExamTicket(tint: tint, compact: true),
                              const SizedBox(width: 4),
                              Expanded(child: title),
                            ],
                          )
                        else
                          title,
                        for (var i = 0; i < lines.count; i++) ...[
                          const SizedBox(height: 2),
                          info(i),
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
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: capsule(hm(entry.span.start)),
                  ),
                ),
              ),
              Positioned(
                bottom: edge,
                left: 2,
                right: 2,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: capsule(
                      entry.span.overnight
                          ? context.fmt('次日%s', [hm(entry.span.end)])
                          : hm(entry.span.end),
                    ),
                  ),
                ),
              ),
            ],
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
