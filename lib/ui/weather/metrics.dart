part of '../weather.dart';

String _windForce(BuildContext c, double speed) {
  const thresholds = [1, 6, 12, 20, 29, 39, 50, 62, 75, 89, 103, 118];
  final n = thresholds.takeWhile((e) => speed >= e).length;
  return n == 0 ? c.tr('静风') : c.fmt('%d级', [n]);
}

String _windName(BuildContext c, Json p) {
  if (p['angle'] == null) return c.tr('风');
  const directions = ['北风', '东北风', '东风', '东南风', '南风', '西南风', '西风', '西北风'];
  return c.tr(directions[(p.real('angle') / 45).round() % 8]);
}

enum _Metric {
  uv('紫外线', ''),
  humidity('湿度', '%'),
  dew('露点', '°'),
  feel('体感', '°'),
  wind('风', 'km/h'),
  pressure('气压', 'hPa'),
  visibility('能见度', 'km'),
  sun('日出 / 日落', '');

  const _Metric(this.title, this.unit);
  final String title, unit;

  String value(num n) =>
      this == visibility || this == wind ? _trim(n) : n.round().toString();

  String description(double n) => switch (this) {
    uv => switch (n.round()) {
      <= 2 => '较弱',
      <= 5 => '中等',
      <= 7 => '较强',
      <= 10 => '很强',
      _ => '极强',
    },
    humidity => switch (n) {
      < 30 => '干燥',
      <= 60 => '舒适，体感宜人',
      <= 80 => '偏潮，略显闷',
      _ => '潮湿',
    },
    dew => switch (n) {
      < 0 => '极干',
      < 10 => '干爽，体感舒服',
      < 16 => '舒适，体感宜人',
      < 20 => '开始发闷',
      < 24 => '闷，汗不易干',
      _ => '非常闷热',
    },
    feel => switch (n) {
      < 0 => '寒冷',
      < 10 => '偏冷',
      < 18 => '凉爽，体感舒适',
      < 26 => '舒适，体感宜人',
      < 30 => '偏热',
      _ => '炎热',
    },
    visibility => switch (n) {
      >= 20 => '通透，视野极佳',
      >= 10 => '良好，视野清晰',
      >= 5 => '一般，略有薄雾',
      _ => '较差',
    },
    _ => '',
  };

  double fraction(double n) => switch (this) {
    uv => n / 11,
    humidity => n / 100,
    dew => (n + 10) / 40,
    feel => (n + 10) / 48,
    visibility => n / 30,
    _ => 0,
  };
  Color get color => switch (this) {
    uv => const Color(0xffea9042),
    wind => const Color(0xff4eb6ac),
    pressure => const Color(0xff3789eb),
    visibility => const Color(0xff7fb2d9),
    feel => const Color(0xffed9851),
    _ => const Color(0xff58c0ea),
  };
}

class _Metrics extends StatelessWidget {
  const _Metrics(this.view);
  final ForecastWindow view;

  @override
  Widget build(BuildContext context) {
    final p = view.report, today = view.today;
    final visible = _Metric.values.where(
      (m) => m == _Metric.sun
          ? today != null && today['sunrise'] != null && today['sunset'] != null
          : p[m.name] != null,
    );
    if (visible.isEmpty) return const SizedBox.shrink();
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      2.4,
    );
    return LayoutBuilder(
      builder: (c, b) {
        const gap = 12.0;
        final columns = ((b.maxWidth + gap) / (146 * scale + gap))
            .floor()
            .clamp(1, 4);
        final width = (b.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final m in visible)
              SizedBox(
                width: width,
                height: 158 + 110 * (scale - 1),
                child: _SkyCard(
                  _MetricContent(m, p, today),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  onTap: () => _showTrend(context, m, p, view.hours, view.days),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MetricContent extends StatelessWidget {
  const _MetricContent(this.metric, this.p, this.today);
  final _Metric metric;
  final Json p;
  final Json? today;
  @override
  Widget build(BuildContext context) {
    final label = switch (metric) {
      _Metric.wind => _windName(context, p),
      _Metric.sun => context.tr('日落'),
      _ => context.tr(metric.title),
    };
    final n = p.real(metric.name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: _muted(context, 14),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        Expanded(
          child: switch (metric) {
            _Metric.sun => _SunTimes(p, today!),
            _Metric.wind || _Metric.pressure => _dial(context, n),
            _ => _reading(context, n),
          },
        ),
      ],
    );
  }

  Widget _dial(BuildContext c, double n) {
    final wind = metric == _Metric.wind;
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: CustomPaint(
          painter: _Gauge(
            p['angle'] == null ? null : p.real('angle'),
            wind ? null : n,
            c.ink,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              FractionallySizedBox(
                widthFactor: wind ? .39 : .75,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      Text(
                        wind ? _windForce(c, n) : metric.value(n),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: wind ? 17 : 28,
                        ),
                      ),
                      if (!wind) Text(metric.unit, style: _muted(c, 12)),
                    ],
                  ),
                ),
              ),
              if (!wind)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    widthFactor: .65,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${c.tr('低')}           ${c.tr('高')}',
                        style: _muted(c, 11),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reading(BuildContext c, double n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          flex: 4,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: metric.value(n),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  height: 1.12,
                ),
                children: [
                  TextSpan(text: ' ${metric.unit}', style: _muted(c, 14)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          flex: 5,
          child: Text(
            c.tr(metric.description(n)),
            style: _muted(c),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 4),
        _MetricBar(metric, n),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _MetricBar extends StatelessWidget {
  const _MetricBar(this.metric, this.value);
  final _Metric metric;
  final double value;
  @override
  Widget build(BuildContext context) {
    final f = metric.fraction(value).clamp(0.0, 1.0);
    final colors = switch (metric) {
      _Metric.uv => const [
        Color(0xff5ac66c),
        Color(0xffefce4b),
        Color(0xffe8933f),
        Color(0xffd9534f),
        Color(0xff9b59b6),
      ],
      _Metric.feel => [for (double n = -10; n <= 38; n += 6) _tempColor(n)],
      _ => null,
    };
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: colors == null ? context.ink.withValues(alpha: .18) : null,
        borderRadius: BorderRadius.circular(4),
        gradient: colors == null ? null : LinearGradient(colors: colors),
      ),
      alignment: colors == null
          ? Alignment.centerLeft
          : Alignment(2 * f - 1, 0),
      child: colors == null
          ? FractionallySizedBox(
              widthFactor: f,
              child: Container(
                decoration: BoxDecoration(
                  color: metric.color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            )
          : const SizedBox.square(
              dimension: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 2)],
                ),
              ),
            ),
    );
  }
}

class _SunTimes extends StatelessWidget {
  const _SunTimes(this.p, this.day);
  final Json p, day;
  @override
  Widget build(BuildContext context) {
    final now = _localTime(context, p);
    final minutes = now.hour * 60 + now.minute;
    final rise = parseHm(day.str('sunrise')), set = parseHm(day.str('sunset'));
    double? progress;
    String label = day.str('date');
    if (rise != null && set != null && rise < set && label == now.iso) {
      if (minutes >= set) {
        label = context.tr('已日落');
      } else {
        final before = minutes < rise;
        if (!before) progress = (minutes - rise) / (set - rise);
        final left = (before ? rise : set) - minutes;
        final h = left ~/ 60, m = left % 60;
        final time = h == 0
            ? context.fmt('%d分钟后', [m])
            : m == 0
            ? context.fmt('%d小时后', [h])
            : context.fmt('%d小时%d分钟后', [h, m]);
        label = before ? '$time ${context.tr('日出')}' : time;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          flex: 2,
          child: CustomPaint(
            size: const Size(double.infinity, 44),
            painter: _SunArc(progress, context.ink),
          ),
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${context.tr('日出')} ${day.str('sunrise')}   ${context.tr('日落')} ${day.str('sunset')}',
            style: _muted(context, 11),
          ),
        ),
      ],
    );
  }
}
