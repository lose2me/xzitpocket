part of '../weather.dart';

class _TrendPlot extends StatefulWidget {
  const _TrendPlot(this.hours, this.field, this.unit, this.color);
  final List<Json> hours;
  final String field, unit;
  final Color color;

  @override
  State<_TrendPlot> createState() => _TrendPlotState();
}

class _TrendPlotState extends State<_TrendPlot> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final rows = widget.hours;
    final values = rows.map((e) => e.real(widget.field)).toList();
    final scale = _PlotScale(values, 94);
    final count = values.length;
    final muted = _muted(context, 11);
    String reading(int i) =>
        '${_clockText(rows[i])} ${_trim(values[i])}${widget.unit}';
    final current = reading(index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          current,
          style: TextStyle(fontWeight: FontWeight.w600, color: context.ink),
        ),
        smallGap,
        Row(
          children: [
            SizedBox(
              height: 117,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_trim(scale.max), style: muted),
                  if (scale.min != scale.max)
                    Text(_trim((scale.max + scale.min) / 2), style: muted),
                  Text(_trim(scale.min), style: muted),
                ],
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: LayoutBuilder(
                builder: (c, b) {
                  void select(double x) {
                    final nearest = (x / math.max(1, b.maxWidth) * (count - 1))
                        .round()
                        .clamp(0, count - 1);
                    if (index != nearest) setState(() => index = nearest);
                  }

                  return Semantics(
                    value: current,
                    increasedValue: index + 1 < count
                        ? reading(index + 1)
                        : null,
                    decreasedValue: index > 0 ? reading(index - 1) : null,
                    onIncrease: index < count - 1
                        ? () => setState(() => index++)
                        : null,
                    onDecrease: index > 0
                        ? () => setState(() => index--)
                        : null,
                    child: GestureDetector(
                      key: ValueKey('weather-plot-${widget.field}'),
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => select(d.localPosition.dx),
                      onHorizontalDragUpdate: (d) => select(d.localPosition.dx),
                      child: SizedBox(
                        height: 117,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _TrendCurve(
                            scale,
                            index,
                            widget.color,
                            c.ink,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        smallGap,
        LayoutBuilder(
          builder: (c, b) {
            final marks = math.min(
              count,
              (b.maxWidth / (MediaQuery.textScalerOf(c).scale(11) * 4))
                  .floor()
                  .clamp(2, 6),
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < marks; i++)
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _clockText(
                          rows[(i * (count - 1) / math.max(1, marks - 1))
                              .round()],
                        ),
                        style: muted,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _TrendCurve extends CustomPainter {
  const _TrendCurve(this.scale, this.index, this.color, this.ink);
  final _PlotScale scale;
  final int index;
  final Color color, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = ink.withValues(alpha: .12)
      ..strokeWidth = .8;
    final base = (size.height - scale.height) / 2;
    for (var i = 0; i <= 2; i++) {
      final y = base + scale.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = [
      for (var i = 0; i < scale.values.length; i++)
        Offset(
          size.width * i / math.max(1, scale.values.length - 1),
          base + scale.at(scale.values[i]),
        ),
    ];
    final line = _connect(points);
    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height - base)
      ..lineTo(0, size.height - base)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .27), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(line, paint);
    paint.style = PaintingStyle.fill;
    for (final p in points) {
      canvas.drawCircle(p, 1.9, paint);
    }
    final focus = points[index];
    canvas.drawLine(
      Offset(focus.dx, base),
      Offset(focus.dx, size.height - base),
      grid,
    );
    canvas.drawCircle(focus, 4, paint);
    canvas.drawCircle(focus, 2.8, paint..color = Colors.white);
  }

  @override
  bool shouldRepaint(_TrendCurve old) =>
      old.scale != scale ||
      old.index != index ||
      old.color != color ||
      old.ink != ink;
}
