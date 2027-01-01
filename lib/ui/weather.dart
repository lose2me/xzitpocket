import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'app_theme.dart';
import 'chrome.dart';
import '../data/weather.dart';
import '../data/forecast.dart';
import 'minute_timer.dart';
import 'kit.dart';
import 'empty_state.dart';

part 'weather/access.dart';
part 'weather/advisories.dart';
part 'weather/sky.dart';
part 'weather/precipitation.dart';
part 'weather/forecast.dart';
part 'weather/metrics.dart';
part 'weather/charts.dart';
part 'weather/details.dart';
part 'weather/trend.dart';
part 'weather/day_marks.dart';

String weatherCity(BuildContext context, Json weather) => weather.flag('nearby')
    ? weather.str('district', context.tr('附近'))
    : weather.str('city', context.tr('选择城市'));

String _condition(BuildContext context, Json row) =>
    context.tr(row.str('condition', weatherName(row.integer('code'))));

String weatherName(int code) => switch (code) {
  0 => '晴',
  1 || 2 => '多云',
  3 => '阴',
  45 || 48 => '雾',
  56 || 57 || 66 || 67 => '冻雨',
  51 || 53 || 55 || 61 || 80 => '小雨',
  63 || 81 => '中雨',
  65 || 82 => '大雨',
  71 || 77 || 85 => '小雪',
  73 => '中雪',
  75 || 86 => '大雪',
  >= 95 => '雷阵雨',
  _ => '多云',
};
String iconFor(int code, {bool night = false}) => switch (weatherName(code)) {
  '晴' => night ? 'sunny_night' : 'sunny',
  '雾' => night ? 'fog_night' : 'fog',
  '阴' => 'overcast',
  '冻雨' => 'ice_rain',
  '小雨' => 'light_rain',
  '中雨' => 'moderate_rain',
  '大雨' => 'heavy_rain',
  '小雪' => 'light_snow',
  '中雪' => 'moderate_snow',
  '大雪' => 'heavy_snow',
  '雷阵雨' => 't_storm',
  _ => night ? 'cloudy_night' : 'cloudy',
};

class WeatherBadge extends StatelessWidget {
  const WeatherBadge({
    super.key,
    required this.now,
    this.compact = false,
    this.color,
  });
  final DateTime now;
  final Color? color;
  final bool compact;

  String _summary(BuildContext context, ForecastWindow view, String temp) {
    final day = view.today;
    final high = day?['high'], low = day?['low'];
    final chance = day?.integer('probability') ?? 0;
    final notice = [
      if (high is num && low is num) '${high.round()}°/${low.round()}°',
      if (chance >= 30) '${context.tr('降水')} $chance%',
    ];
    if (notice.isEmpty && view.nowcast.isNotEmpty) {
      final headline = object(view.report['nowcast']).str('headline');
      if (headline.isNotEmpty) notice.add(headline);
    }
    if (notice.isEmpty && view.report['angle'] != null) {
      notice.add(_windName(context, view.report));
    }
    return ['$temp°C', _condition(context, view.report), ...notice].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final feed = context.model.weather;
    final weather = feed.current;
    final alert = objects(weather['alerts']).firstOrNull;
    final temp = weather.str('temp'), code = weather.integer('code');
    if (compact && temp.isEmpty) return const SizedBox.shrink();
    final view = ForecastWindow(weather, now);
    final size = compact ? 22.0 : 23.0;
    return NexioPress(
      onTap: () => context.push(const WeatherPage(fromHome: true)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 2, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (temp.isEmpty)
              Icon(Icons.near_me_rounded, color: context.secondary, size: 16)
            else
              Image.asset(
                'assets/images/icon_${iconFor(code, night: view.isNight())}.webp',
                height: size,
                width: size,
              ),
            SizedBox(width: compact ? 5 : 4),
            Flexible(
              child: Text(
                temp.isEmpty
                    ? context.tr(
                        feed.place != null
                            ? '天气离线中 点击重试'
                            : feed.issue == WeatherIssue.location
                            ? '定位走丢了 点击重试'
                            : '需要定位权限 点击授权',
                      )
                    : compact
                    ? '$temp°'
                    : _summary(context, view, temp),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color ?? context.secondary,
                  fontSize: compact ? 17 : 14,
                  fontWeight: compact ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ),
            if (alert != null) ...[
              const SizedBox(width: 6),
              _AlertBadge(alert),
            ],
            if (!compact && temp.isNotEmpty) ...[
              const SizedBox(width: 2),
              NexioIcon(
                NexioSymbol.chevronForward,
                size: 14,
                color: context.secondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class WeatherPage extends StatefulWidget {
  const WeatherPage({super.key, this.fromHome = false});
  final bool fromHome;
  @override
  State<WeatherPage> createState() => _WeatherState();
}

enum _Choice { city, nearby, refresh }

class _WeatherState extends State<WeatherPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final _timer = MinuteTimer(
    () => context.read.clock(),
    () => setState(() {}),
  );
  final _seconds = ValueNotifier(0.0);
  final _wetness = ValueNotifier(1.0);
  late final _scroll = ScrollController()..addListener(_fade);
  late final Ticker _ticker;
  Duration _previous = Duration.zero;
  bool _visible = false, _motion = false;

  void _advance(Duration elapsed) {
    final delta = elapsed - _previous;
    if (delta.inMicroseconds < 15500) return;
    _previous = elapsed;
    _seconds.value += delta.inMicroseconds / Duration.microsecondsPerSecond;
  }

  void _fade() {
    final px = _scroll.offset * MediaQuery.devicePixelRatioOf(context);
    _wetness.value = (1 - px / 360).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_advance);
    WidgetsBinding.instance.addObserver(this);
    if (widget.fromHome) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final feed = context.read.weather;
        if (feed.current.isEmpty) {
          _lookup(feed.place == null ? _Choice.nearby : _Choice.refresh);
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        context.model.weather.current.isNotEmpty;
    _motion =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        context.glass != GlassMaterial.solid;
    _syncTimer(WidgetsBinding.instance.lifecycleState);
  }

  void _syncTimer(AppLifecycleState? state) {
    final active =
        _visible && (state == null || state == AppLifecycleState.resumed);
    if (active && _motion && !_ticker.isActive) {
      _previous = Duration.zero;
      _ticker.start();
    } else if (!active || !_motion) {
      _ticker.stop();
    }
    if (active) {
      _timer.start();
    } else {
      _timer.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncTimer(state);
    if (_visible && state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  void dispose() {
    _timer.stop();
    _ticker.dispose();
    _scroll.dispose();
    _seconds.dispose();
    _wetness.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final _themes = AppThemes();
  bool _busy = false;
  String _error = '';
  WeatherPlace? _retry;

  Future<WeatherPlace?> _search(WeatherFeed feed) async {
    final city = await editText(
      context,
      '选择城市',
      hint: '城市名称',
      description: context.fmt('使用 Open-Meteo 搜索城市，选中后通过 %s 查询天气。', [
        _providers(context, feed.source),
      ]),
    );
    if (city == null || !mounted || city.trim().isEmpty) return null;
    final results = await feed.service.find(
      city,
      language: locales[Strings.of(context)].languageCode,
    );
    if (!mounted) return null;
    return choose(context, '选择城市', {
      for (final result in results) result.place: result.label,
    }, literalOptions: true);
  }

  Future<WeatherPlace?> _locate() async {
    final agreed = await confirm(
      context,
      '使用大致位置',
      context.fmt('只获取一次位置，经纬度保留一位小数。通过 %s 查询天气，刷新时复用这个区域，不会重新定位。', [
        _providers(context, context.read.weather.source),
      ]),
    );
    if (!mounted || !agreed) return null;
    return WeatherPlace.near(
      await context.read.device.call<Object?>('weatherLocation'),
    );
  }

  Future<void> _lookup(_Choice choice) async {
    if (_busy) return;
    final feed = context.read.weather;
    setState(() {
      _busy = true;
      _error = '';
    });
    WeatherPlace? place;
    try {
      place = switch (choice) {
        _Choice.city => await _search(feed),
        _Choice.nearby => await _locate(),
        _Choice.refresh => _retry ?? feed.place,
      };
      if (place == null || !mounted) return;
      await feed.refresh(place, withAir: true);
      _retry = null;
    } on PlatformException catch (e) {
      if (!mounted) return;
      feed.report(
        e.code == 'DENIED' ? WeatherIssue.denied : WeatherIssue.location,
      );
      _error = switch (e.code) {
        'DENIED' => '未获定位权限，可手动选择城市',
        'DISABLED' => '定位服务已关闭，可手动选择城市',
        _ => '无法获取大致位置，请手动选择城市',
      };
    } on Exception {
      if (!mounted) return;
      // The feed records a failed forecast. Keep its area for a retry,
      // even if the first lookup never made it into the cache.
      if (place != null) {
        _retry = feed.current.isEmpty ? place : null;
      } else if (choice == _Choice.nearby) {
        feed.report(WeatherIssue.location);
        _error = '无法获取大致位置，请手动选择城市';
      } else {
        _error = '未找到城市，请检查城市名和网络';
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final p = m.weather.current;
    final view = ForecastWindow(p, m.clock());
    if (p.isEmpty) return _page(context, m, view);
    final night = view.isNight(fallback: context.dark);
    _themes.update(m.prefs);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(darkSurface: night),
      child: Theme(
        data: night ? _themes.dark : _themes.light,
        child: Builder(builder: (c) => _page(c, m, view)),
      ),
    );
  }

  Widget _page(BuildContext c, AppModel m, ForecastWindow view) {
    final p = view.report;
    final hasData = p.isNotEmpty;
    final days = view.days;
    final hours = view.hours;
    final rain = view.rainfall;
    final air = view.air;
    final alerts = objects(p['alerts']);
    final indices = objects(p['indices']);
    final manage = !widget.fromHome || !hasData;
    final failed =
        !_busy &&
        _error.isEmpty &&
        m.weather.issue == WeatherIssue.network &&
        (_retry != null || m.weather.place != null);
    final search = _busy ? null : () => _lookup(_Choice.city);
    final refresh = _busy ? null : () => _lookup(_Choice.refresh);
    final sky = _Sky(view, c.dark);
    Widget glass(Widget card) =>
        _motion && sky.wet ? _Drops(sky.rain, _seconds, _wetness, card) : card;
    return PageShell(
      '天气',
      maxWidth: hasData ? 1280 : 680,
      scrollController: _scroll,
      background: hasData ? sky.background(_seconds) : null,
      foreground: _motion && (sky.icy || sky.wet)
          ? IgnorePointer(
              child: RepaintBoundary(
                child: sky.icy
                    ? _Ice(sky.kind, _seconds)
                    : ValueListenableBuilder(
                        valueListenable: _wetness,
                        builder: (c, opacity, _) => opacity == 0
                            ? const SizedBox.shrink()
                            : CustomPaint(
                                key: const ValueKey('weather-rain'),
                                painter: _Rain(sky, _seconds, opacity),
                                willChange: true,
                              ),
                      ),
              ),
            )
          : null,
      actions: [
        if (hasData && _busy && (ModalRoute.isCurrentOf(c) ?? true))
          const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (hasData)
          PageAction(NexioSymbol.refresh, '刷新', refresh, size: 27),
      ],
      children: [
        if (hasData) const SizedBox(height: 1),
        if (_error.isNotEmpty || (failed && hasData))
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 16),
            child: Semantics(
              liveRegion: true,
              child: Text(c.tr(failed ? '天气服务暂不可用，已保留上次结果' : _error)),
            ),
          ),
        if (!hasData && _error.isEmpty) ...[
          if (_busy || failed)
            _WeatherStatus(retry: failed ? refresh : null)
          else
            _SkyCard(
              PageEmptyState(
                NexioSymbol.cloudFill,
                '暂无天气数据',
                m.weather.place == null ? '点按选择城市，或使用大致位置' : '点按刷新',
              ),
              padding: EdgeInsets.zero,
              onTap: m.weather.place == null ? search : refresh,
            ),
          gap,
        ],
        if (hasData) ...[
          LayoutBuilder(
            builder: (context, b) {
              final hero = glass(
                _HeroCard(p, view.today, air, search, refresh, sky.hero),
              );
              final notices = [
                if (alerts.isNotEmpty) ...[gap, _WeatherAlerts(alerts)],
                if (view.nowcast.any((v) => (v ?? 0) > .1)) ...[
                  gap,
                  glass(_Nowcast(object(p['nowcast']), view.nowcast)),
                ] else if (view.nowcast.isEmpty &&
                    rain.any((r) => r.real('rain') > 0)) ...[
                  gap,
                  glass(_Rainfall(rain)),
                ],
              ];
              final advice = [
                if (indices.isNotEmpty) ...[gap, _Indices(indices)],
              ];
              final hourly = glass(_Hourly(view));
              final daily = alerts.isEmpty ? glass(_Daily(days)) : _Daily(days);
              final metrics = _Metrics(view);
              const gutter = 16.0;
              final width = MediaQuery.sizeOf(context).width;
              // A split view needs room for at least eight hourly columns.
              final spread =
                  width >= 1050 &&
                  b.maxWidth >= 2 * 8 * _Hourly.cellWidth(context) + gutter &&
                  days.isNotEmpty &&
                  hours.isNotEmpty;
              Widget stack(List<Widget> items) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items,
              );
              if (!spread) {
                final inset = (width - 600).clamp(0.0, 600.0) * .18;
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: stack([
                    hero,
                    ...notices,
                    if (hours.isNotEmpty) ...[gap, hourly],
                    if (days.isNotEmpty) ...[gap, daily],
                    gap,
                    metrics,
                    ...advice,
                  ]),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: stack([hero, ...notices, gap, daily])),
                  const SizedBox(width: gutter),
                  Expanded(child: stack([hourly, gap, metrics, ...advice])),
                ],
              );
            },
          ),
          gap,
          _WeatherSources(p),
        ],
        if (manage) ...[
          if (hasData) gap,
          _WeatherAccess(
            feed: m.weather,
            search: search,
            locate: _busy ? null : () => _lookup(_Choice.nearby),
            clear: _busy
                ? null
                : () {
                    _retry = null;
                    m.weather.clear();
                    setState(() => _error = '');
                  },
          ),
        ],
      ],
    );
  }
}

class _WeatherStatus extends StatelessWidget {
  const _WeatherStatus({this.retry});
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    hint: retry == null ? null : context.tr('重试'),
    child: _SkyCard(
      Column(
        children: [
          Text(
            context.tr(retry == null ? '正在获取天气…' : '天气没拿到'),
            style: TextStyle(fontSize: 15, color: context.ink),
            textAlign: TextAlign.center,
          ),
          if (retry != null) ...[
            const SizedBox(height: 6),
            Text(
              context.tr('网络或数据源抽风了，再试一次'),
              style: _muted(context),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
      onTap: retry,
    ),
  );
}

class _SkyCard extends StatelessWidget {
  const _SkyCard(
    this.child, {
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.hero,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Gradient? hero;

  @override
  Widget build(BuildContext context) {
    final dark = context.dark;
    final solid = context.glass == GlassMaterial.solid;
    final base = dark ? const Color(0xff0b1220) : Colors.white;
    return NexioPress(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              width: .7,
              color: Colors.white.withValues(alpha: dark ? .10 : .34),
            ),
          ),
          color: solid
              ? context.card
              : base.withValues(alpha: dark ? .46 : .42),
        ),
        child: Container(
          padding: padding,
          decoration: hero == null || solid
              ? null
              : BoxDecoration(gradient: hero),
          child: child,
        ),
      ),
    );
  }
}

TextStyle _muted(BuildContext c, [double size = 13]) => TextStyle(
  fontSize: size,
  color: c.ink.withValues(alpha: c.dark ? .64 : .7),
);
String _clockText(Json r) {
  final time = r.str('time');
  return time.length >= 16 ? time.substring(11, 16) : '';
}

String _trim(num n) => n.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
Widget _weatherIcon(BuildContext c, Json point, {double size = 25}) {
  final code = point.integer('code');
  final night = point.integer('day', 1) == 0 || point.flag('night');
  return Image.asset(
    'assets/images/icon_${iconFor(code, night: night)}.webp',
    width: size,
    height: size,
    semanticLabel: _condition(c, point),
  );
}
