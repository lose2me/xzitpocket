part of '../weather.dart';

class _TrendDays extends StatelessWidget {
  const _TrendDays(this.metric, this.days);
  final _Metric metric;
  final List<Json> days;

  @override
  Widget build(BuildContext context) {
    final feels = metric == _Metric.feel;
    final sun = metric == _Metric.sun;
    final temperatures = feels
        ? [
            for (final d in days)
              <String, dynamic>{'high': d['feelHigh'], 'low': d['feelLow']},
          ]
        : null;
    final range = temperatures == null ? null : _TempRange(temperatures);
    final maxWind = metric == _Metric.wind
        ? math.max(
            20.0,
            (days.map((d) => d.real('wind')).reduce(math.max) / 10).ceil() *
                10.0,
          )
        : 0.0;
    final labelStyle = _muted(context);
    final valueStyle = TextStyle(
      fontSize: sun ? 12 : 13,
      fontWeight: sun ? FontWeight.normal : FontWeight.w500,
    );
    Widget mark(int i) {
      if (range != null) return range.bar(context, temperatures![i]);
      final d = days[i];
      return CustomPaint(
        size: const Size(double.infinity, 22),
        painter: _DayMark(
          metric,
          sun ? parseHm(d.str('sunrise'))?.toDouble() : d.real(metric.name),
          sun ? parseHm(d.str('sunset'))?.toDouble() : maxWind,
          context.ink,
          context.card,
        ),
      );
    }

    Text label(Json d) => Text(_dayName(context, d), style: labelStyle);
    Text reading(Json d) {
      final n = '${metric.value(d.real(metric.name))}${metric.unit}';
      return Text(
        sun ? '${d.str('sunrise')} → ${d.str('sunset')}' : n,
        semanticsLabel: metric == _Metric.wind
            ? '${_windName(context, d)} $n'
            : null,
        style: valueStyle,
        textAlign: TextAlign.end,
      );
    }

    return LayoutBuilder(
      builder: (c, b) {
        final scale = MediaQuery.textScalerOf(c).scale(13) / 13;
        if (b.maxWidth < 226 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, d) in days.indexed) ...[
                if (i > 0) const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [label(d), if (!feels) reading(d)],
                ),
                mark(i),
              ],
            ],
          );
        }

        // Share column widths across days so the seven marks use the same ruler.
        return Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            2: IntrinsicColumnWidth(),
          },
          children: [
            for (final (i, d) in days.indexed)
              TableRow(
                children: [
                  label(d),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: mark(i),
                  ),
                  if (!feels) reading(d),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _DayMark extends CustomPainter {
  const _DayMark(this.metric, this.value, this.limit, this.ink, this.surface);
  final _Metric metric;
  final double? value, limit;
  final Color ink, surface;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, y = size.height / 2;
    final v = value;
    if (v == null || w < 16) return;
    final track = ink.withValues(alpha: .12);
    final paint = Paint()..strokeCap = StrokeCap.round;
    void line(double x0, double x1, double width, Color color) {
      paint
        ..strokeWidth = width
        ..color = color;
      canvas.drawLine(Offset(x0, y), Offset(x1, y), paint);
    }

    void tick(double x, double height) {
      paint
        ..strokeWidth = 1
        ..color = ink.withValues(alpha: .45);
      canvas.drawLine(
        Offset(x, y - height / 2),
        Offset(x, y + height / 2),
        paint,
      );
    }

    void bar(
      double l,
      double r,
      Color color, {
      double height = 6,
      double radius = 3,
      Gradient? gradient,
    }) {
      final rect = Rect.fromLTRB(l, y - height / 2, r, y + height / 2);
      paint
        ..color = color
        ..shader = gradient?.createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        paint,
      );
    }

    switch (metric) {
      case _Metric.uv:
        final level = _uvLevel(v);
        final width = (w - 12) / 5;
        for (var i = 0; i < 5; i++) {
          final x = i * (width + 3);
          bar(
            x,
            x + width,
            _uvColors[i].withValues(alpha: i <= level ? 1 : .14),
            height: 7,
            radius: 2,
          );
        }
      case _Metric.pressure:
        final middle = w / 2;
        final delta = (v - _normalPressure) / 20;
        final width = (delta.abs() * middle).clamp(4.0, middle);
        bar(0, w, track);
        if (delta >= 0) {
          bar(middle, middle + width, metric.color);
        } else {
          bar(middle - width, middle, const Color(0xff7fa8c9));
        }
        tick(middle, 12);
      case _Metric.wind:
        final x = (w * v / limit!).clamp(7.0, w - 1);
        final color = ink.withValues(alpha: .7);
        line(0, w, 1, track);
        line(2, x - 2.75, 2, color);
        canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..lineTo(x - 5, y - 2.75)
            ..lineTo(x - 5, y + 2.75)
            ..close(),
          paint,
        );
      case _Metric.visibility:
        line(0, w, 1, ink.withValues(alpha: .35));
        for (int i = 0; i <= 3; i++) {
          tick(w * i / 3, 6);
        }
        final center = Offset((metric.fraction(v) * w).clamp(4.5, w - 4.5), y);
        canvas.drawCircle(center, 4.5, paint..color = metric.color);
        canvas.drawCircle(center, 1.9, paint..color = surface);
      case _Metric.sun:
        bar(0, w, track);
        final end = limit;
        if (end == null || v == end) return;
        const gradient = LinearGradient(
          colors: [Color(0x73f6be5c), Color(0xfff6be5c), Color(0x73f6be5c)],
        );
        final rise = w * v / 1440, set = w * end / 1440;
        if (rise < set) {
          bar(rise, set, Colors.white, gradient: gradient);
        } else {
          bar(rise, w, Colors.white, gradient: gradient);
          bar(0, set, Colors.white, gradient: gradient);
        }
      case _Metric.humidity || _Metric.dew || _Metric.feel:
        final f = metric.fraction(v);
        bar(0, w, track);
        if (f > 0) bar(0, (w * f).clamp(6.0, w), metric.color);
    }
  }

  @override
  bool shouldRepaint(_DayMark old) =>
      old.metric != metric ||
      old.value != value ||
      old.limit != limit ||
      old.ink != ink ||
      old.surface != surface;
}
