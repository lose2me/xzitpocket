part of '../weather.dart';

class _HeroCard extends StatelessWidget {
  const _HeroCard(
    this.p,
    this.day,
    this.air,
    this.search,
    this.refresh,
    this.sky,
  );
  final Json p, air;
  final Gradient sky;
  final Json? day;
  final VoidCallback? search, refresh;

  @override
  Widget build(BuildContext context) {
    final temp = p.str('temp');
    final now = _localTime(context, p);
    final time = p.str('time');
    final updated = time.startsWith(now.iso) ? _clockText(p) : time;
    final aqi = air.integer('aqi', -1);
    final color = _airColor(aqi, context.dark);
    return _SkyCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: NexioPress(
                  onTap: search,
                  child: Text(
                    weatherCity(context, p),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              if (updated.isNotEmpty)
                Flexible(
                  child: NexioPress(
                    onTap: refresh,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        refresh == null
                            ? context.tr('正在刷新')
                            : context.fmt('更新于 %s', [updated]),
                        style: _muted(context, 12),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$temp°',
                    style: const TextStyle(
                      fontSize: 72,
                      fontWeight: FontWeight.w500,
                      height: 78 / 72,
                      letterSpacing: -.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _condition(context, p),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (p['feel'] != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          context.fmt('体感 %s°', [p.real('feel').round()]),
                          style: _muted(context),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (day case final d?)
                Text(
                  context.fmt('最高 %s° 最低 %s°', [
                    d.real('high').toInt(),
                    d.real('low').toInt(),
                  ]),
                  style: _muted(context),
                ),
              if (aqi >= 0 || air['pm25'] != null || air['pm10'] != null)
                NexioPress(
                  onTap: () => _showAir(context, air),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _airTint(aqi).withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Text(
                        aqi < 0
                            ? context.tr('空气质量')
                            : context.fmt('空气 %s', [
                                '$aqi ${context.tr(_airLevel(air))}',
                              ]),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      hero: sky,
    );
  }
}

class _Rainfall extends StatelessWidget {
  const _Rainfall(this.points);
  final List<Json> points;
  @override
  Widget build(BuildContext context) {
    final bars = points
        .map((r) => r['rain'] == null ? null : r.real('rain'))
        .toList();
    final peak = bars.nonNulls.fold(0.0, math.max);
    final missing = bars.contains(null) || bars.length != 8;
    final label = missing
        ? '短时降水'
        : peak > 0
        ? '预计两小时内有降水'
        : '预计两小时内无降水';
    final style = _muted(context, 12);
    final start = parseHm(_clockText(points.first));
    final names = [
      if (start != null) hm((start + 1425) % 1440),
      _clockText(points[(points.length - 1) ~/ 2]),
      _clockText(points.last),
    ];
    return _SkyCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(context.tr(label), style: _muted(context, 14)),
              Text(context.tr('毫米 / 15 分钟'), style: style),
            ],
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: 65,
                      width: double.infinity,
                      child: Semantics(
                        label: [
                          for (final r in points)
                            '${_clockText(r)} ${r['rain'] ?? '—'} mm',
                        ].join(', '),
                        child: CustomPaint(
                          painter: _RainBars(
                            bars,
                            math.max(1, peak.ceilToDouble()),
                            context.dark,
                          ),
                        ),
                      ),
                    ),
                    smallGap,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final name in names)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(name, style: style),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                children: [
                  Text('${math.max(1, peak.ceil())}', style: style),
                  const SizedBox(height: 25),
                  Text('0', style: style),
                  const SizedBox(height: 21),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

TextStyle _forecastHeading(BuildContext context) =>
    _muted(context).copyWith(fontWeight: FontWeight.w500, letterSpacing: .3);

class _Hourly extends StatelessWidget {
  const _Hourly(this.view);
  final ForecastWindow view;

  static double textScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(13) / 13;

  static double cellWidth(BuildContext context) =>
      60 * textScale(context).clamp(1.0, 2.5);

  String _hourLabel(Json hour) {
    final label = _clockText(hour);
    return label.startsWith('0') ? label.substring(1) : label;
  }

  @override
  Widget build(BuildContext context) {
    final p = view.report, hours = view.hours;
    final active = view.showObservation ? 1 : -1;
    final points = [
      hours.first,
      if (view.showObservation)
        {
          ...p,
          'temp': p.integer('temp'),
          'day': context.dark ? 0 : 1,
          'night': context.dark,
        },
      ...hours.skip(1).take(view.showObservation ? 22 : 23),
    ];
    final values = [for (final r in points) r.real('temp')];
    final scale = textScale(context);
    final width = cellWidth(context);
    const curveTop = 6.0;
    final labelHeight = 22 * scale;
    final y = _PlotScale(values, 62, margin: .5);
    final dark = context.dark;
    final highlight = dark ? const Color(0xff51a4fc) : const Color(0xff1657a7);
    final nowLabel = context.tr('现在');
    return _SkyCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Text(
              hours.length == 24 ? context.tr('24 小时预报') : context.tr('逐小时预报'),
              style: _forecastHeading(context),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: bounce,
            child: CustomPaint(
              painter: _TemperatureLine(
                y,
                width,
                dark,
                labelHeight + curveTop,
                active,
              ),
              child: Row(
                children: [
                  for (var i = 0; i < points.length; i++)
                    SizedBox(
                      width: width,
                      child: Column(
                        children: [
                          SizedBox(
                            height: labelHeight,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                i == active ? nowLabel : _hourLabel(points[i]),
                                style: _muted(context, 12).copyWith(
                                  color: i == active ? highlight : null,
                                  fontWeight: i == active
                                      ? FontWeight.w500
                                      : null,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 78 + scale * 26,
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: curveTop + y.at(values[i]) + 10,
                                ),
                                child: Text(
                                  '${values[i].toInt()}°',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 34,
                            child: Center(
                              child: _weatherIcon(context, points[i], size: 24),
                            ),
                          ),
                          SizedBox(
                            height: scale * 20,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                points[i].real('probability') >= 20
                                    ? '${points[i].integer('probability')}%'
                                    : points[i]['wind'] == null
                                    ? '—'
                                    : _windForce(
                                        context,
                                        points[i].real('wind'),
                                      ),
                                style: _muted(context, 11).copyWith(
                                  color: points[i].real('probability') >= 20
                                      ? highlight
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      padding: const EdgeInsets.only(top: 16, bottom: 8),
    );
  }
}

String _dayName(BuildContext c, Json d) {
  final date = parseDate(d['date']);
  if (date == null) return d.str('date');
  final local = _localTime(c, c.read.weather.current);
  final day = date.daysFrom(local);
  return switch (day) {
    0 => c.tr('今天'),
    1 => c.tr('明天'),
    2 when Strings.of(c) != 4 => c.tr('后天'),
    < 0 => c.fmt('%d月%d日', [date.month, date.day]),
    _ => c.weekday(date.weekday),
  };
}

class _Daily extends StatelessWidget {
  const _Daily(this.days);
  final List<Json> days;
  @override
  Widget build(BuildContext context) {
    final range = _TempRange(days);
    final title = days.length == 7
        ? context.tr('未来 7 天预报')
        : context.fmt('未来 %d 天预报', [days.length]);
    return _SkyCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: _forecastHeading(context)),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (c, b) {
              final large =
                  b.maxWidth < 256 * MediaQuery.textScalerOf(c).scale(14) / 14;
              return Column(
                children: [
                  for (final d in days)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Flex(
                        direction: large ? Axis.vertical : Axis.horizontal,
                        crossAxisAlignment: large
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.center,
                        children: [
                          _dailyHalf(
                            large,
                            52,
                            Row(
                              children: [
                                Expanded(
                                  flex: 20,
                                  child: Text(
                                    _dayName(c, d),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 22,
                                  child: Text(
                                    _condition(c, d),
                                    style: const TextStyle(fontSize: 15),
                                  ),
                                ),
                                Expanded(
                                  flex: 10,
                                  child: Center(
                                    child: ExcludeSemantics(
                                      child: _weatherIcon(c, d, size: 24),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (large) const SizedBox(height: 6),
                          _dailyHalf(
                            large,
                            48,
                            range.bar(c, d, aligned: !large),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          Divider(color: context.ink.withValues(alpha: .1), height: 4),
          NexioPress(
            onTap: () => _showDays(context, days, range),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 13, bottom: 11),
                child: Text(context.tr('查看更多信息'), style: _muted(context, 16)),
              ),
            ),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 1),
    );
  }

  Widget _dailyHalf(bool large, int flex, Widget child) =>
      large ? child : Expanded(flex: flex, child: child);
}

class _TempRange {
  _TempRange(List<Json> days)
    : min = days.map((r) => r.real('low')).reduce(math.min),
      max = days.map((r) => r.real('high')).reduce(math.max);
  final double min, max;

  Widget bar(BuildContext c, Json d, {bool aligned = false}) {
    // Keep the range and both numbers in fixed columns across all seven days.
    Widget degree(int flex, Text child) => aligned
        ? Expanded(
            flex: flex,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: child,
            ),
          )
        : child;
    final low = d.real('low'), high = d.real('high');
    final span = math.max(max - min, .01);
    return Row(
      children: [
        degree(31, Text('${low.toInt()}°', style: _muted(c, 15))),
        if (aligned) const Spacer(flex: 5) else const SizedBox(width: 7),
        Expanded(
          flex: 36,
          child: LayoutBuilder(
            builder: (c, b) {
              final width = b.maxWidth;
              final length = math.min(
                width,
                math.max(6.0, width * (high - low) / span),
              );
              final dx = (width * (low - min) / span).clamp(
                0.0,
                width - length,
              );
              return Container(
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: c.ink.withValues(alpha: .14),
                ),
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(left: dx),
                  child: Container(
                    width: length,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      gradient: LinearGradient(
                        colors: [_tempColor(low), _tempColor(high)],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (!aligned) const SizedBox(width: 7),
        degree(
          24,
          Text(
            '${high.toInt()}°',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _Nowcast extends StatelessWidget {
  const _Nowcast(this.cast, this.values);
  final Json cast;
  final List<double?> values;

  // Each two-minute bin uses one third of the chart for each intensity band.
  double? _intensity(int i) {
    final a = values[i], b = values.elementAtOrNull(i + 1);
    final v = a == null || b == null ? a ?? b : (a + b) / 2;
    return switch (v) {
      null => null,
      <= .25 => v / .25 / 3,
      <= .36 => (1 + (v - .25) / .11) / 3,
      _ => math.min(1.0, (2 + (v - .36) / .19) / 3),
    };
  }

  @override
  Widget build(BuildContext context) {
    final description = [
      cast.str('detail'),
      cast.str('headline'),
      context.tr('短时降水'),
    ].firstWhere((s) => s.isNotEmpty);
    final bars = [for (var i = 0; i < values.length; i += 2) _intensity(i)];
    final height = math.max(
      64.0,
      MediaQuery.textScalerOf(context).scale(11) * 5,
    );
    return _SkyCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(description, style: _muted(context).copyWith(height: 19 / 13)),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: height,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _RainBars(
                          bars,
                          1,
                          context.dark,
                          minutes: true,
                        ),
                      ),
                    ),
                    smallGap,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final label in ['现在', '1小时后', '2小时后'])
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                context.tr(label),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final label in ['大', '中', '小'])
                    SizedBox(
                      height: height / 3,
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          context.tr(label),
                          style: _muted(context, 11),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
    );
  }
}
