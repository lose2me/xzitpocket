import 'dart:convert';
import '../domain/values.dart';
import 'forecast.dart';
import 'network.dart';

enum WeatherSource {
  automatic('best_match', '多源融合（推荐）'),
  cma('cma_grapes_global', 'CMA GRAPES'),
  ecmwf('ecmwf_ifs025', 'ECMWF IFS'),
  gfs('gfs_seamless', 'NOAA GFS');

  const WeatherSource(this.key, this.label);
  final String key, label;
  static WeatherSource read(Object? key) =>
      values.firstWhere((source) => source.key == key, orElse: () => automatic);
}

class WeatherPlace {
  const WeatherPlace(
    this.name,
    this.latitude,
    this.longitude, {
    this.nearby = false,
  });
  final bool nearby;

  /// Reject malformed native data and round again before any request or
  /// persistence, even if a platform returned a more precise coordinate.
  factory WeatherPlace.near(Object? raw) {
    if (raw case [final num lat, final num lon]
        when lat.isFinite &&
            lon.isFinite &&
            lat.abs() <= 90 &&
            lon.abs() <= 180) {
      return WeatherPlace(
        '附近',
        (lat * 10).round() / 10,
        (lon * 10).round() / 10,
        nearby: true,
      );
    }
    throw const FormatException('无法获取大致位置，请手动选择城市');
  }
  final String name;
  final double latitude, longitude;

  static WeatherPlace? read(Json p) {
    final name = p.str('city', p.str('name')).trim();
    final lat = p.real('latitude', double.nan),
        lon = p.real('longitude', double.nan);
    if (name.isEmpty ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      return null;
    }
    if (p.flag('nearby')) return WeatherPlace.near([lat, lon]);
    return WeatherPlace(limited(name, 100), lat, lon);
  }
}

typedef CityMatch = ({WeatherPlace place, String label});

class WeatherService {
  const WeatherService([this.network = const Network()]);
  final Network network;

  Future<List<CityMatch>> find(String city, {required String language}) async {
    final url = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': city.trim(),
      'language': language,
      'count': '10',
    });
    final data = object(
      jsonDecode(await network.request(url, limit: 256 * 1024)),
    );
    final results = <CityMatch>[];
    for (final p in objects(data['results'])) {
      final place = WeatherPlace.read(p);
      if (place == null) continue;
      results.add((
        place: place,
        label: [
          place.name,
          p.str('admin1'),
          p.str('country'),
        ].where((s) => s.isNotEmpty).toSet().join(' '),
      ));
    }
    if (results.isEmpty) throw const FormatException('未找到城市，请检查城市名和网络');
    return results;
  }

  Map<String, String> _position(WeatherPlace place) => {
    'latitude': '${place.latitude}',
    'longitude': '${place.longitude}',
    'timezone': 'auto',
  };

  Future<Json> fetch(
    WeatherPlace place, {
    WeatherSource source = WeatherSource.automatic,
  }) async {
    final url = Uri.https('api.open-meteo.com', '/v1/forecast', {
      ..._position(place),
      'models': source.key,
      'current': Forecast.readings.values.join(','),
      'hourly': Forecast.hourly.values.join(','),
      'daily': [...Forecast.daily.values, 'sunrise', 'sunset'].join(','),
      'forecast_hours': '24',
      'forecast_days': '7',
      'minutely_15': 'precipitation',
      'forecast_minutely_15': '9',
    });
    final data = object(
      decodeJson(
        await network.request(
          url,
          limit: 256 * 1024,
          timeout: const Duration(seconds: 10),
        ),
      ),
    );
    return {
      'city': place.name,
      'latitude': place.latitude,
      'longitude': place.longitude,
      if (place.nearby) 'nearby': true,
      ...Forecast.read(data),
    };
  }

  Future<Json> air(WeatherPlace place) async {
    final url = Uri.https('air-quality-api.open-meteo.com', '/v1/air-quality', {
      ..._position(place),
      'current': Forecast.pollutants.values.join(','),
      'hourly': 'us_aqi',
      'forecast_hours': '24',
    });
    final data = object(
      decodeJson(
        await network.request(
          url,
          limit: 64 * 1024,
          timeout: const Duration(seconds: 6),
        ),
      ),
    );
    return Forecast.air(data);
  }

  static List<Json> dailyForecast(Json data) => Forecast.days(data);
}

/// The chosen city is private to this installation. A late reply can never
/// restore a cleared city or supersede a more recent selection.
class WeatherFeed {
  WeatherFeed(this.service, this.prefs, this.clock, this.notify);
  final WeatherService service;
  final Json prefs;
  final DateTime Function() clock;
  final void Function() notify;
  int _revision = 0;
  bool _refreshing = false;
  int? _lastAutomaticAttempt;
  static const _interval = Duration(minutes: 15);
  Json get current => object(prefs['forecast']);
  WeatherPlace? get place => WeatherPlace.read(current);

  WeatherSource get source => WeatherSource.read(prefs['weatherSource']);
  WeatherSource get currentSource => WeatherSource.read(current['model']);

  void choose(WeatherSource value) {
    if (value == source) return;
    _invalidate();
    prefs['weatherSource'] = value.key;
    notify();
  }

  void _invalidate() {
    _revision++;
    _refreshing = false;
    _lastAutomaticAttempt = null;
  }

  void clear() {
    _invalidate();
    prefs.remove('forecast');
    prefs.remove('refreshWeather');
    notify();
  }

  Future<void> refresh(
    WeatherPlace city, {
    bool automatic = false,
    bool withAir = false,
  }) async {
    if (automatic && (_refreshing || !enabled)) return;
    if (!automatic) _lastAutomaticAttempt = null;
    final revision = ++_revision;
    _refreshing = true;
    bool valid() => revision == _revision && (!automatic || enabled);
    try {
      final extra = withAir
          ? service.air(city).onError<Exception>((_, _) => <String, dynamic>{})
          : null;
      final result = await service.fetch(city, source: source);
      if (!valid()) return;
      prefs['forecast'] = {
        ...result,
        'model': source.key,
        if (withAir) 'includeAir': true,
        'fetched': clock().millisecondsSinceEpoch,
      };
      notify();
      if (extra != null) {
        final air = await extra;
        if (valid() && air['aqi'] != null) {
          prefs['forecast'] = {...current, 'air': air};
          notify();
        }
      }
    } finally {
      if (revision == _revision) _refreshing = false;
    }
  }

  bool get enabled =>
      prefs.flag('weather', true) && prefs.flag('refreshWeather');
  Future<void> onToday() async {
    if (!enabled || _refreshing) return;
    final city = place;
    if (city == null) return;
    final now = clock().millisecondsSinceEpoch;
    bool recent(int? time) =>
        time != null && now >= time && now - time < _interval.inMilliseconds;
    if (recent(_lastAutomaticAttempt) ||
        (currentSource == source && recent(current.integer('fetched')))) {
      return;
    }
    _lastAutomaticAttempt = now;
    try {
      await refresh(
        city,
        automatic: true,
        withAir: current.flag('includeAir') || current['air'] != null,
      );
    } on Exception {
      // Keep the last successful forecast. Manual refresh exposes failures.
    }
  }

  void dispose() {
    _revision++;
  }
}
