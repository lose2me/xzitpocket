import 'dart:ui' as ui;

import 'package:flutter/physics.dart';

import 'week_grid_layout.dart';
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

/// The date strip belongs to the main tab header. It stays still when the
/// timetable below pages between weeks. Only a column count change moves it.
class WeekdayRow extends StatefulWidget {
  const WeekdayRow({
    super.key,
    required this.dates,
    required this.wide,
    required this.today,
    required this.labelColor,
    required this.onDate,
  });
  final List<DateTime> dates;
  final bool wide;
  final DateTime today;
  final Color labelColor;
  final ValueChanged<DateTime>? onDate;

  @override
  State<WeekdayRow> createState() => _WeekdayRowState();
}

class _WeekdayRowState extends State<WeekdayRow>
    with SingleTickerProviderStateMixin {
  late final columns = AnimationController.unbounded(
    vsync: this,
    value: widget.dates.length.toDouble(),
  );
  List<DateTime> leaving = const [];

  @override
  void didUpdateWidget(WeekdayRow old) {
    super.didUpdateWidget(old);
    final count = widget.dates.length;
    if (count == old.dates.length) return;
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      columns.value = count.toDouble();
      leaving = const [];
      return;
    }
    leaving = [...old.dates, ...leaving].skip(count).toList();
    columns
        .animateWith(
          SpringSimulation(
            SpringDescription.withDampingRatio(mass: 1, stiffness: 900),
            columns.value,
            count.toDouble(),
            columns.velocity,
            snapToEnd: true,
          ),
        )
        .then((_) {
          if (mounted && leaving.isNotEmpty) setState(() => leaving = const []);
        });
  }

  @override
  void dispose() {
    columns.dispose();
    super.dispose();
  }

  Widget cell(int i, DateTime day) {
    final today = day == widget.today;
    final ink = today ? context.scheduleAccent : widget.labelColor;
    final name = context.weekday(i + 1, short: Strings.of(context) == 3);
    final label = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              style: TextStyle(
                fontSize: widget.wide ? 15 : 13,
                letterSpacing: 0,
                height: 1.25,
                fontWeight: today ? FontWeight.w700 : FontWeight.w400,
                color: ink,
              ),
            ),
            Text(
              day.shortDate,
              style: TextStyle(
                fontSize: widget.wide ? 12.5 : 11,
                letterSpacing: 0,
                height: 1.25,
                color: today ? ink : ink.withValues(alpha: .4),
              ),
            ),
          ],
        ),
      ),
    );
    final select = widget.onDate;
    if (select == null || i >= widget.dates.length) return label;
    return NexioPress(onTap: () => select(day), child: label);
  }

  @override
  Widget build(BuildContext context) {
    final days = [...widget.dates, ...leaving];
    final cells = [for (final (i, day) in days.indexed) cell(i, day)];
    return Padding(
      padding: EdgeInsets.only(
        left: WeekGridLayout.railWidth(widget.wide),
        right: WeekGridLayout.endInset(widget.wide),
      ),
      child: LayoutBuilder(
        builder: (_, box) => AnimatedBuilder(
          animation: columns,
          builder: (_, _) {
            final width = box.maxWidth / columns.value;
            Widget place(int i) {
              final visible = (columns.value - i).clamp(0.0, 1.0);
              final blur = (1 - visible) * 8;
              return Positioned(
                left: i * width,
                width: width,
                top: 0,
                bottom: 0,
                child: visible == 1
                    ? cells[i]
                    : Opacity(
                        opacity: visible,
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: blur,
                            sigmaY: blur,
                            tileMode: TileMode.decal,
                          ),
                          child: cells[i],
                        ),
                      ),
              );
            }

            return Stack(
              children: [for (int i = 0; i < cells.length; i++) place(i)],
            );
          },
        ),
      ),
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
      final timeColor = c.withValues(alpha: active ? 1 : .4);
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
              _smallText(hm(span.start), letter - 4, timeColor),
              _smallText(hm(span.end), letter - 4, timeColor),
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
    for (int i = 0; i <= columns; i++) {
      final x = i == columns
          ? size.width - .5
          : rail + (size.width - rail) * i / columns;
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
