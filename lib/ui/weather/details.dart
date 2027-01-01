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
                    const SizedBox(width: 16),
                    PageAction(
                      NexioSymbol.normalClose,
                      '关闭',
                      () => Navigator.pop(context),
                      size: 22,
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: heading,
                      ),
                    ),
                    const SizedBox(width: 64),
                  ],
                ),
                Flexible(
                  child: SingleChildScrollView(
                    physics: bounce,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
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

String _airLevel(Json air) {
  final aqi = air.integer('aqi');
  if (air['standard'] == 'cn') {
    return switch (aqi) {
      <= 50 => '优',
      <= 100 => '良',
      <= 150 => '轻度污染',
      <= 200 => '中度污染',
      <= 300 => '重度污染',
      _ => '严重污染',
    };
  }
  return switch (aqi) {
    <= 50 => '优',
    <= 100 => '中等',
    <= 150 => '对敏感人群不健康',
    <= 200 => '不健康',
    <= 300 => '非常不健康',
    _ => '危险',
  };
}

String _airTip(int aqi) => switch (aqi) {
  <= 50 => '空气很好，随便呼吸',
  <= 100 => '可以正常户外活动',
  <= 150 => '敏感人群少在外面久待',
  <= 200 => '戴口罩，别去跑步',
  _ => '尽量待在室内，关窗',
};
Color _airTint(int aqi) => switch (aqi) {
  < 0 => const Color(0xff8a8a8a),
  <= 50 => const Color(0xff47b881),
  <= 100 => const Color(0xffe8b23a),
  <= 150 => const Color(0xffe8833a),
  <= 200 => const Color(0xffd9534f),
  _ => const Color(0xff9b59b6),
};
Color _airColor(int aqi, bool dark) => switch (aqi) {
  < 0 => dark ? const Color(0xffbfbfbf) : const Color(0xff595959),
  <= 50 => dark ? const Color(0xff50c699) : const Color(0xff096240),
  <= 100 => dark ? const Color(0xffffd860) : const Color(0xff795500),
  <= 150 => dark ? const Color(0xffffae50) : const Color(0xff943700),
  <= 200 => dark ? const Color(0xffff7f77) : const Color(0xffa2191a),
  <= 300 => dark ? const Color(0xffdc9cff) : const Color(0xff632387),
  _ => dark ? const Color(0xffff91b2) : const Color(0xff7b1638),
};

Widget _section(BuildContext c, String label) => Padding(
  padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
  child: Text(label, style: _muted(c).copyWith(fontWeight: FontWeight.w500)),
);
Widget _surface(BuildContext c, Widget child) => Container(
  decoration: BoxDecoration(
    color: c.dark ? Colors.white.withValues(alpha: .085) : c.card,
    borderRadius: BorderRadius.circular(22),
  ),
  padding: const EdgeInsets.all(14),
  child: child,
);

void _showAir(BuildContext c, Json air) {
  final aqi = air.integer('aqi', -1);
  final chinese = air['standard'] == 'cn';
  final color = _airColor(aqi, c.dark);
  final names = {
    'pm25': 'PM2.5',
    'pm10': 'PM10',
    'so2': 'SO₂',
    'no2': 'NO₂',
    'o3': 'O₃',
    'co': 'CO',
  }..removeWhere((k, _) => air[k] == null);
  String concentration(String key) =>
      _trim(air.real(key) / (key == 'co' ? 1000 : 1));
  Color tint(String key) => air['${key}Aqi'] == null
      ? c.ink
      : _airColor(air.integer('${key}Aqi'), c.dark);
  final hours = objects(air['hours']);
  _openWeatherDetail(c, c.tr('空气质量'), [
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 14),
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            aqi < 0 ? '—' : '$aqi',
            style: TextStyle(
              color: color,
              fontSize: 43,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (aqi >= 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: _airTint(aqi).withValues(alpha: .14),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Text(
                c.tr(_airLevel(air)),
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    ),
    if (chinese || aqi < 0)
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
        child: Text(
          c.tr(aqi < 0 ? '数据源没有给 AQI，只列浓度' : _airTip(aqi)),
          style: _muted(c),
        ),
      ),
    if (names.isNotEmpty) ...[
      _surface(
        c,
        LayoutBuilder(
          builder: (c, b) {
            final scale = MediaQuery.textScalerOf(c).scale(12) / 12;
            final count = (b.maxWidth / (45 * scale)).floor().clamp(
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
                            concentration(entry.key),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: tint(entry.key),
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
    ],
    if (hours.isNotEmpty) ...[
      _section(c, hours.length == 24 ? c.tr('24 小时空气') : c.tr('逐小时空气质量')),
      _surface(c, _TrendPlot(hours)),
    ],
    gap,
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        [
          if (air.str('primary').isNotEmpty)
            c.fmt('首要污染物 %s', [air.str('primary')]),
          if (names.isNotEmpty) c.tr('单位 μg/m³（CO 为 mg/m³）'),
          if (aqi >= 0)
            c.tr(
              chinese
                  ? '空气质量采用中国 AQI 标准。'
                  : '空气质量来自 CAMS ENSEMBLE / Open-Meteo，采用美国 AQI 标准。',
            ),
        ].join('\n'),
        style: _muted(c, 11),
      ),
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
      if (day.str('sunrise').isNotEmpty)
        '${context.tr('日出')} ${day.str('sunrise')}',
      if (day.str('sunset').isNotEmpty)
        '${context.tr('日落')} ${day.str('sunset')}',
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
                      [
                        _condition(context, day),
                        if (day.str('nightCondition').isNotEmpty &&
                            day.str('nightCondition') != day.str('condition'))
                          context.tr(day.str('nightCondition')),
                      ].join(' / '),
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

void _showTrend(BuildContext c, _Metric m, ForecastWindow view) {
  final p = view.report;
  final n = p.real(m.name);
  final sun = m == _Metric.sun;
  final title = c.tr(m.title);
  final hourly = view.hours.where((h) => h[m.name] != null).toList();
  final (value, unit, caption) = switch (m) {
    _Metric.wind => (
      _windForce(c, n),
      '',
      '${_windName(c, p)} ${m.value(n)} km/h',
    ),
    _Metric.sun => (
      _sunStatus(c, p, view.today!).label,
      '',
      "${c.tr('日出')} ${view.today!.str('sunrise')} ${c.tr('日落')} ${view.today!.str('sunset')}",
    ),
    _ => (m.value(n), m.unit, c.tr(m.description(n))),
  };
  final degree = unit == '°';
  final daily = view.days
      .where(
        (d) => sun
            ? d['sunrise'] != null && d['sunset'] != null
            : m == _Metric.feel
            ? d['feelHigh'] != null && d['feelLow'] != null
            : d[m.name] != null,
      )
      .toList();
  _openWeatherDetail(c, c.fmt('%s走势', [title]), [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: degree
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: value.length > 6 ? 24 : 38,
                    height: value.length > 6 ? 1.25 : 1.11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (unit.isNotEmpty)
                  Padding(
                    padding: degree
                        ? const EdgeInsets.only(top: 5, left: 1)
                        : const EdgeInsets.only(bottom: 6, left: 4),
                    child: Text(unit, style: _muted(c, degree ? 17 : 14)),
                  ),
              ],
            ),
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(caption, style: _muted(c)),
          ],
        ],
      ),
    ),
    if (hourly.isNotEmpty) ...[
      _section(c, hourly.length == 24 ? c.tr('未来 24 小时') : c.tr('逐小时预报')),
      _surface(c, _TrendPlot(hourly, m)),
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
