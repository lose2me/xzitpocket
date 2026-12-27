import '../domain/grid.dart';
import 'chrome.dart';
import 'kit.dart';

Widget _smallText(String str, double size, Color color, {bool bold = false}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        str,
        maxLines: 1,
        style: TextStyle(
          fontSize: size,
          height: 1.14,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          color: color,
        ),
      ),
    );

class WeekdayRow extends StatelessWidget {
  const WeekdayRow({
    super.key,
    required this.dates,
    required this.rail,
    required this.letter,
    required this.today,
    required this.labelColor,
    required this.onDate,
  });
  final List<DateTime> dates;
  final double rail, letter;
  final DateTime today;
  final Color labelColor;
  final ValueChanged<DateTime> onDate;
  @override
  Widget build(BuildContext context) {
    Widget weekday(int i) {
      final day = dates[i];
      final active = day == today;
      final c = active ? context.scheduleAccent : labelColor;
      final name = context.weekday(i + 1, short: Strings.of(context) == 3);
      return Expanded(
        child: NexioPress(
          onTap: () => onDate(day),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _smallText(name, letter, c, bold: active),
                _smallText(
                  day.shortDate,
                  letter - 2.5,
                  c.withValues(alpha: active ? 1 : .5),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        SizedBox(width: rail),
        for (int i = 0; i < dates.length; i++) weekday(i),
      ],
    );
  }
}

class SectionGuides extends StatelessWidget {
  const SectionGuides({
    super.key,
    required this.axis,
    required this.rail,
    required this.columns,
    required this.letter,
    required this.chrome,
    required this.style,
    required this.glass,
    required this.minute,
  });
  final GridAxis axis;
  final double rail, letter;
  final int columns;
  final ScheduleChrome chrome;
  final Json style;
  final bool glass;
  final int? minute;

  @override
  Widget build(BuildContext context) {
    final lessons = axis.lessons;
    final labelColor = chrome.ink;
    final minutes = minute;
    Widget marker(
      double top,
      double height,
      Span span,
      String name, {
      bool extra = false,
    }) {
      final active =
          !extra &&
          minutes != null &&
          minutes >= span.start &&
          minutes < span.end;
      final c = active ? context.scheduleAccent : labelColor;
      final timeColor = c.withValues(alpha: active ? 1 : .5);
      return Positioned(
        top: top + 2,
        height: height - 4,
        width: rail,
        left: 0,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (name.isNotEmpty)
                _smallText(name, extra ? 11 : letter, c, bold: active || extra),
              _smallText(hm(span.start), letter - 3.5, timeColor),
              _smallText(hm(span.end), letter - 3.5, timeColor),
            ],
          ),
        ),
      );
    }

    Widget breakBand(String title) {
      final child = Center(
        child: _smallText(
          context.tr(title),
          11,
          labelColor.withValues(alpha: glass ? .83 : .5),
        ),
      );
      if (glass) {
        return ScheduleGlass(
          style: style,
          radius: 12,
          tint: chrome.surface(style, highlight: true),
          child: child,
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          color: labelColor.withValues(alpha: .032),
          borderRadius: BorderRadius.circular(12),
        ),
        child: child,
      );
    }

    return Stack(
      children: [
        if (style.flag('gridLines'))
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('week-grid-lines'),
                painter: _WeekGrid(
                  axis,
                  rail,
                  columns,
                  labelColor.withValues(alpha: chrome.dark ? .09 : .05),
                ),
              ),
            ),
          ),
        for (int i = 0; i < lessons.length; i++)
          marker(axis.tops[i], axis.row, lessons[i].span, lessons[i].label),
        for (final r in axis.layout.gaps.values)
          if (r.label.isNotEmpty)
            marker(r.top, r.height, r.span, context.tr(r.label), extra: true),
        for (final band in axis.layout.bands)
          marker(band.row.top, band.row.height, band.row.span, '', extra: true),
        for (final div in axis.separators)
          Positioned(
            top: div.top,
            left: 4,
            right: 4,
            height: 20,
            child: breakBand(div.name),
          ),
      ],
    );
  }
}

/// Leave empty break bands clear. Real lessons during a break still get
/// complete cells, including the early and late rows in a sparse week.
class _WeekGrid extends CustomPainter {
  const _WeekGrid(this.axis, this.rail, this.columns, this.ink);
  final GridAxis axis;
  final double rail;
  final int columns;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 1;
    final excluded = [
      for (final sep in axis.separators) (sep.top - 2, sep.top + 22),
      for (final band in axis.layout.bands) (band.row.top, band.row.bottom),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final lines = <double>{
      0,
      axis.height,
      ...axis.tops,
      for (final v in axis.tops) v + axis.row,
      for (final gap in axis.layout.gaps.values) ...[gap.top, gap.bottom],
    };
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final y in lines) {
      canvas.drawLine(Offset(rail, y), Offset(size.width, y), paint);
    }
    for (int i = 0; i < columns; i++) {
      final x = rail + (size.width - rail) * i / columns;
      double start = 0;
      for (final (top, bottom) in excluded) {
        canvas.drawLine(Offset(x, start), Offset(x, top), paint);
        start = bottom;
      }
      canvas.drawLine(Offset(x, start), Offset(x, size.height), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WeekGrid oldDelegate) =>
      oldDelegate.axis != axis ||
      oldDelegate.rail != rail ||
      oldDelegate.columns != columns ||
      oldDelegate.ink != ink;
}
