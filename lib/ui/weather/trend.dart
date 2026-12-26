part of '../weather.dart';

const _normalPressure = 1013.0;
const _cold = Color(0xff5aa9e6),
    _warm = Color(0xfff2c14e),
    _hot = Color(0xffe85d4a);

/// Fixed physical ranges for humidity and UV, a symmetric pressure scale,
/// and local padding for temperature so flat days remain legible.
_PlotScale _hourlyScale(List<double> values, _Metric? metric) {
  final lo = values.reduce(math.min), hi = values.reduce(math.max);
  _PlotScale axis(double min, double max) =>
      _PlotScale.fixed(values, 92, min, max);
  switch (metric) {
    case null:
      return _PlotScale.fixed(values, 104, 0, (hi ~/ 50 + 1) * 50.0);
    case _Metric.humidity:
      return axis(0, 100);
    case _Metric.uv:
      return axis(0, math.max(11, (hi * 1.2).ceilToDouble()));
    case _Metric.wind:
      return axis(0, math.max(20, (hi * 1.2 / 5).ceil() * 5.0));
    case _Metric.visibility:
      return axis(0, math.max(10, (hi * 1.2).ceilToDouble()));
    case _Metric.pressure:
      final span =
          math.max(5, math.max(_normalPressure - lo, hi - _normalPressure)) *
          1.4;
      return axis(_normalPressure - span, _normalPressure + span);
    default:
      final pad = math.max(1, (hi - lo) * .15);
      return axis((lo - pad).floorToDouble(), (hi + pad).ceilToDouble());
  }
}

class _TrendPlot extends StatefulWidget {
  _TrendPlot(this.hours, [this.metric])
    : scale = _hourlyScale([
        for (final h in hours) h.real(metric?.name ?? 'aqi'),
      ], metric);
  final List<Json> hours;
  final _Metric? metric;
  final _PlotScale scale;

  @override
  State<_TrendPlot> createState() => _TrendPlotState();
}

class _TrendPlotState extends State<_TrendPlot> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final rows = widget.hours, scale = widget.scale, metric = widget.metric;
    final air = metric == null;
    final count = rows.length;
    final now = _localTime(context, context.read.weather.current);
    final currentHour = rows.first
        .str('time')
        .startsWith('${now.iso}T${digits(now.hour)}:');
    final muted = _muted(context, 10);
    String value(double n) =>
        metric == null ? _trim(n) : '${metric.value(n)}${metric.unit}';
    String reading(int i) => '${_clockText(rows[i])} ${value(scale.values[i])}';
    final current = reading(index);
    final labels = [scale.max, (scale.max + scale.min) / 2, scale.min];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              current,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.ink,
              ),
            ),
            if (air)
              Text(
                context.fmt('最高 %d 最低 %d', [
                  scale.values.reduce(math.max).round(),
                  scale.values.reduce(math.min).round(),
                ]),
                style: _muted(context, 12),
              ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!air)
              SizedBox(
                height: 112,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final n in labels)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(value(n), style: muted),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (c, b) {
                  void select(double x) {
                    final t = (x / math.max(1, b.maxWidth)).clamp(0.0, 1.0);
                    final nearest = air
                        ? math.min((t * count).floor(), count - 1)
                        : (t * (count - 1)).round();
                    if (index != nearest) setState(() => index = nearest);
                  }

                  final marks = math.min(
                    count,
                    (b.maxWidth / MediaQuery.textScalerOf(c).scale(36))
                        .floor()
                        .clamp(2, air ? 5 : 6),
                  );
                  return Column(
                    children: [
                      Semantics(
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
                          key: ValueKey(
                            'weather-plot-${metric?.name ?? 'aqi'}',
                          ),
                          behavior: HitTestBehavior.opaque,
                          dragStartBehavior: DragStartBehavior.down,
                          onHorizontalDragDown: (d) =>
                              select(d.localPosition.dx),
                          onHorizontalDragUpdate: (d) =>
                              select(d.localPosition.dx),
                          child: RepaintBoundary(
                            child: CustomPaint(
                              size: Size(b.maxWidth, air ? 104 : 112),
                              painter: _TrendCurve(
                                scale,
                                index,
                                metric,
                                c.ink,
                                c.dark,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (marks > 1) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (var i = 0; i < marks; i++)
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    i == 0 && currentHour
                                        ? c.tr('现在')
                                        : _clockText(
                                            rows[math.min(
                                              count - 1,
                                              i *
                                                  (air ? count : count - 1) ~/
                                                  (marks - 1),
                                            )],
                                          ),
                                    style: _muted(c, 11),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TrendCurve extends CustomPainter {
  const _TrendCurve(this.scale, this.index, this.metric, this.ink, this.dark);
  final _PlotScale scale;
  final int index;
  final _Metric? metric;
  final Color ink;
  final bool dark;

  void _bars(Canvas canvas, Size size) {
    final values = scale.values;
    final step = size.width / values.length;
    final width = step - math.min(3.0, step * .3);
    final paint = Paint();
    for (int i = 0; i < values.length; i++) {
      final x = step * (i + .5);
      final y = math.min(size.height - 4, scale.at(values[i]));
      final bar = Rect.fromLTRB(x - width / 2, y, x + width / 2, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, Radius.circular(math.min(4, width / 2))),
        paint..color = _airColor(values[i].round(), dark),
      );
      if (index == i) {
        canvas.drawCircle(
          Offset(x, math.min(y + width / 2, size.height - 2)),
          math.min(2, width / 3),
          paint..color = Colors.white,
        );
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final kind = metric;
    if (kind == null) return _bars(canvas, size);
    final temp = kind == _Metric.feel || kind == _Metric.dew;
    final color = kind.color;
    final grid = Paint()
      ..color = ink.withValues(alpha: .12)
      ..strokeWidth = 1;
    final plot = Rect.fromLTWH(
      4,
      10,
      math.max(0, size.width - 8),
      scale.height,
    );
    for (var i = 0; i <= 2; i++) {
      final y = plot.top + plot.height * i / 2;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
    }
    if (temp || kind == _Metric.pressure) {
      final value = temp
          ? (scale.values.reduce(math.min) + scale.values.reduce(math.max)) / 2
          : _normalPressure;
      final y = plot.top + scale.at(value);
      final dash = Paint()
        ..color = color.withValues(alpha: .35)
        ..strokeWidth = 1;
      for (double x = plot.left; x < plot.right; x += 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, plot.right), y),
          dash,
        );
      }
    }
    final points = [
      for (var i = 0; i < scale.values.length; i++)
        Offset(
          plot.left + plot.width * i / math.max(1, scale.values.length - 1),
          plot.top + scale.at(scale.values[i]),
        ),
    ];
    final line = _connect(points);
    final colors = temp ? [_hot, _warm, _cold] : [color, color];
    Shader gradient(List<Color> colors) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
    ).createShader(plot);
    canvas.drawPath(
      Path.from(line)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close(),
      Paint()
        ..shader = gradient([
          colors.first.withValues(alpha: .2),
          if (temp) _warm.withValues(alpha: .10),
          colors.last.withValues(alpha: .02),
        ]),
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    if (temp) paint.shader = gradient(colors);
    canvas.drawPath(line, paint);
    paint
      ..style = PaintingStyle.fill
      ..shader = null;
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final t = (p.dy - plot.top) / plot.height;
      final tint = !temp
          ? color
          : t < .5
          ? Color.lerp(_hot, _warm, t * 2)!
          : Color.lerp(_warm, _cold, t * 2 - 1)!;
      final focus = index == i;
      if (focus) {
        canvas.drawLine(
          Offset(p.dx, plot.top),
          Offset(p.dx, plot.bottom),
          grid,
        );
      }
      canvas.drawCircle(p, focus ? 3.5 : 1.8, paint..color = tint);
      if (focus) canvas.drawCircle(p, 1.6, paint..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_TrendCurve old) =>
      old.scale != scale ||
      old.index != index ||
      old.metric != metric ||
      old.ink != ink ||
      old.dark != dark;
}
