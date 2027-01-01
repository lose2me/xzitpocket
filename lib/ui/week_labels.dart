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
          height: 1.2,
          letterSpacing: 0,
          fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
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
    required this.chrome,
    required this.onDate,
  });
  final List<DateTime> dates;
  final bool wide;
  final DateTime today;
  final ScheduleChrome chrome;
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
    final ink = today ? context.scheduleAccent : widget.chrome.ink;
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
                color: today ? ink : widget.chrome.actions,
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
        left: WeekGridLayout.firstColumn(widget.wide),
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
    required this.chrome,
    required this.style,
    required this.wide,
    required this.minute,
  });
  final GridAxis axis;
  final double rail;
  final int columns;
  final ScheduleChrome chrome;
  final Json style;
  final bool wide;
  final int? minute;

  @override
  Widget build(BuildContext context) {
    final lessons = axis.lessons;
    final labelColor = chrome.ink;
    final minutes = minute;
    final inset = WeekGridLayout.startInset(wide);
    final margin = wide ? inset : 4.0;
    Widget marker(
      double top,
      double height,
      Span span,
      String name, {
      bool extra = false,
      bool named = false,
    }) {
      final active =
          !extra &&
          minutes != null &&
          minutes >= span.start &&
          minutes < span.end;
      final c = active ? context.scheduleAccent : labelColor;
      final timeStyle = TextStyle(
        fontSize: 10,
        height: 1.2,
        letterSpacing: 0,
        color: active ? c : chrome.actions,
      );
      final width = rail - inset;
      return Positioned(
        // Optically center the three baselines within a period.
        top: top + 2.5,
        height: height - 4,
        width: width,
        left: inset,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (name.isNotEmpty)
                // A long custom label must not also shrink both clock times.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width),
                  child: _smallText(
                    name,
                    named || extra ? 11 : 14,
                    c,
                    bold: active || named || extra,
                  ),
                ),
              Text(hm(span.start), style: timeStyle),
              Text(hm(span.end), style: timeStyle),
            ],
          ),
        ),
      );
    }

    Widget breakBand(String title) {
      final dynamicColor = context.model.prefs.flag('monet');
      final high = dynamicColor
          ? Theme.of(context).colorScheme.surfaceContainerHigh
          : null;
      final ink = chrome.actions;
      return scheduleBand(
        context,
        style: style,
        radius: 10,
        color: chrome.breakSurface(style, high),
        child: Center(child: _smallText(context.tr(title), 11, ink)),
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
          marker(
            axis.tops[i],
            axis.row,
            lessons[i].span,
            lessons[i].label,
            named: lessons[i].name.isNotEmpty,
          ),
        for (final r in axis.layout.gaps.values)
          if (r.label.isNotEmpty)
            marker(r.top, r.height, r.span, context.tr(r.label), extra: true),
        for (final band in axis.layout.bands)
          marker(band.row.top, band.row.height, band.row.span, '', extra: true),
        for (final div in axis.separators)
          Positioned(
            top: div.top,
            left: margin,
            right: margin - WeekGridLayout.endInset(wide),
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
