part of '../weather.dart';

void _openWeatherDetail(BuildContext c, String title, List<Widget> content) {
  sheet<void>(
    c,
    Builder(
      builder: (context) {
        return Material(
          color: context.dark ? const Color(0xff212328) : context.bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.ink.withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Row(
                  children: [
                    const SizedBox(width: 14),
                    Glyph(
                      Icons.close_rounded,
                      '关闭',
                      () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: heading,
                      ),
                    ),
                    const SizedBox(width: 60),
                  ],
                ),
                Flexible(
                  child: SingleChildScrollView(
                    physics: bounce,
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: content,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
    full: true,
  );
}

String _airLevel(int aqi) => switch (aqi) {
  <= 50 => '优',
  <= 100 => '中等',
  <= 150 => '对敏感人群不健康',
  <= 200 => '不健康',
  <= 300 => '非常不健康',
  _ => '危险',
};
Color _airColor(int aqi, bool dark) => switch (aqi) {
  <= 50 => dark ? const Color(0xff50c699) : const Color(0xff096240),
  <= 100 => dark ? const Color(0xffffd860) : const Color(0xff795500),
  <= 150 => dark ? const Color(0xffffae50) : const Color(0xff943700),
  <= 200 => dark ? const Color(0xffff7f77) : const Color(0xffa2191a),
  <= 300 => dark ? const Color(0xffdc9cff) : const Color(0xff632387),
  _ => dark ? const Color(0xffff91b2) : const Color(0xff7b1638),
};

Widget _section(BuildContext c, String label) => Padding(
  padding: const EdgeInsets.fromLTRB(8, 18, 8, 9),
  child: Text(
    label,
    style: _muted(c, 14).copyWith(fontWeight: FontWeight.w500),
  ),
);
Widget _surface(BuildContext c, Widget child) => Container(
  decoration: BoxDecoration(
    color: c.dark ? Colors.white.withValues(alpha: .085) : c.card,
    borderRadius: BorderRadius.circular(22),
  ),
  padding: const EdgeInsets.all(15),
  child: child,
);

void _showAir(BuildContext c, Json air) {
  final aqi = air.integer('aqi');
  final color = _airColor(aqi, c.dark);
  final names = {
    'pm25': 'PM2.5',
    'pm10': 'PM10',
    'so2': 'SO₂',
    'no2': 'NO₂',
    'o3': 'O₃',
    'co': 'CO',
  }..removeWhere((k, _) => air[k] == null);
  final hours = objects(air['hours']);
  _openWeatherDetail(c, c.tr('空气质量'), [
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 14),
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '$aqi',
            style: TextStyle(
              color: color,
              fontSize: 43,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            c.tr(_airLevel(aqi)),
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
    if (names.isNotEmpty) ...[
      _surface(
        c,
        LayoutBuilder(
          builder: (c, b) {
            final scale = MediaQuery.textScalerOf(c).scale(12) / 12;
            final count = (b.maxWidth / (48 * scale)).floor().clamp(
              1,
              names.length,
            );
            return Wrap(
              runSpacing: 12,
              alignment: WrapAlignment.spaceEvenly,
              children: [
                for (final entry in names.entries)
                  SizedBox(
                    width: (b.maxWidth - .01) / count,
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _trim(air.real(entry.key)),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                        ),
                        Text(entry.value, style: _muted(c, 11)),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      smallGap,
      Text(c.tr('污染物浓度单位为 μg/m³'), style: _muted(c, 12)),
    ],
    if (hours.isNotEmpty) ...[
      _section(c, hours.length == 24 ? c.tr('24 小时空气') : c.tr('逐小时空气质量')),
      _surface(c, _TrendPlot(hours, 'aqi', '', color)),
    ],
    gap,
    Text(
      c.tr('空气质量来自 CAMS ENSEMBLE / Open-Meteo，采用美国 AQI 标准。'),
      style: _muted(c, 12),
    ),
  ]);
}

void _showDays(BuildContext c, List<Json> days, _TempRange range) {
  _openWeatherDetail(c, c.tr('每日详情'), [
    _surface(
      c,
      Column(
        children: [
          for (final d in days) ...[
            if (d != days.first)
              Divider(height: 30, color: c.ink.withValues(alpha: .1)),
            _DayBlock(d, range),
          ],
        ],
      ),
    ),
  ]);
}

class _DayBlock extends StatelessWidget {
  const _DayBlock(this.day, this.range);
  final Json day;
  final _TempRange range;

  @override
  Widget build(BuildContext context) {
    final date = parseDate(day['date']);
    final prob = day.integer('probability');
    final facts = [
      if (day['uv'] != null) '${context.tr('紫外线')} ${day.real('uv').round()}',
      if (day['wind'] != null)
        '${_windName(context, day)} ${_trim(day.real('wind'))} km/h',
      if (day['rain'] != null) '${_trim(day.real('rain'))} mm',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (c, b) {
            final large =
                b.maxWidth < 265 * MediaQuery.textScalerOf(c).scale(14) / 14;
            final label = Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                text: date == null
                    ? day.str('date')
                    : c.fmt('%d月%d日', [date.month, date.day]),
                children: [
                  TextSpan(text: ' ${_dayName(c, day)}', style: _muted(c, 15)),
                ],
              ),
            );
            if (large) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [label, smallGap, range.bar(c, day)],
              );
            }
            return Row(
              children: [
                Expanded(child: label),
                Expanded(child: range.bar(c, day)),
              ],
            );
          },
        ),
        smallGap,
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(child: _weatherIcon(context, day)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      context.tr(weatherName(day.integer('code'))),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
              if (day['probability'] != null)
                Text(
                  '${context.tr('降水概率')} $prob%',
                  style: _muted(
                    context,
                    14,
                  ).copyWith(color: prob >= 20 ? context.accent : null),
                ),
            ],
          ),
        ),
        if (facts.isNotEmpty) ...[
          smallGap,
          Text(facts.join(' '), style: _muted(context)),
        ],
      ],
    );
  }
}

void _showTrend(
  BuildContext c,
  _Metric m,
  Json p,
  List<Json> hours,
  List<Json> days,
) {
  final n = p.real(m.name);
  final wind = m == _Metric.wind, sun = m == _Metric.sun;
  final title = c.tr(m.title);
  final hourly = hours.where((h) => h[m.name] != null).toList();
  final caption = wind
      ? '${_windName(c, p)} ${m.value(n)} km/h'
      : c.tr(m.description(n));
  final daily = days
      .where(
        (d) => sun
            ? d['sunrise'] != null && d['sunset'] != null
            : m == _Metric.feel
            ? d['feelHigh'] != null && d['feelLow'] != null
            : d[m.name] != null,
      )
      .toList();
  _openWeatherDetail(c, c.fmt('%s走势', [title]), [
    if (!sun)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              wind ? _windForce(c, n) : '${m.value(n)} ${m.unit}'.trim(),
              style: const TextStyle(fontSize: 37, fontWeight: FontWeight.w600),
            ),
            if (caption.isNotEmpty) Text(caption, style: _muted(c, 14)),
          ],
        ),
      ),
    if (hourly.isNotEmpty) ...[
      _section(c, hourly.length == 24 ? c.tr('未来 24 小时') : c.tr('逐小时预报')),
      _surface(c, _TrendPlot(hourly, m.name, m.unit, m.color)),
    ],
    if (daily.isNotEmpty) ...[
      _section(
        c,
        daily.length == 7
            ? c.tr('未来 7 天预报')
            : c.fmt('未来 %d 天预报', [daily.length]),
      ),
      _surface(c, _TrendDays(m, daily)),
    ],
    if (hourly.isEmpty && daily.isEmpty)
      _section(c, c.tr('数据源只给了当前读数，没有逐时 / 逐日预报')),
  ]);
}

class _TrendDays extends StatelessWidget {
  const _TrendDays(this.metric, this.days);
  final _Metric metric;
  final List<Json> days;
  @override
  Widget build(BuildContext context) {
    final range = metric == _Metric.feel
        ? _TempRange([
            for (final d in days) {'high': d['feelHigh'], 'low': d['feelLow']},
          ])
        : null;
    return Column(
      children: [
        for (final d in days)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Flexible(
                  flex: 2,
                  fit: FlexFit.tight,
                  child: Text(_dayName(context, d), style: _muted(context)),
                ),
                if (range != null)
                  Expanded(
                    flex: 6,
                    child: range.bar(context, {
                      'high': d['feelHigh'],
                      'low': d['feelLow'],
                    }),
                  )
                else if (metric == _Metric.sun)
                  Expanded(
                    flex: 6,
                    child: FittedBox(
                      alignment: Alignment.centerRight,
                      fit: BoxFit.scaleDown,
                      child: Text('${d.str('sunrise')} → ${d.str('sunset')}'),
                    ),
                  )
                else ...[
                  if (metric == _Metric.pressure || metric == _Metric.wind)
                    Expanded(
                      flex: 3,
                      child: Text(
                        metric == _Metric.wind ? _windName(context, d) : '',
                        style: _muted(context),
                      ),
                    )
                  else
                    Expanded(
                      flex: 3,
                      child: _MetricBar(metric, d.real(metric.name)),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${metric.value(d.real(metric.name))}${metric.unit}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
