import '../../domain/values.dart';
import '../forecast.dart';
import '../network.dart';
import 'china.dart';
import 'fusion.dart';
import 'source.dart';
import 'xiaomi.dart';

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
  WeatherService([this._network, this.clock = DateTime.now]);
  final Network? _network;
  final DateTime Function() clock;
  NetworkScope? _scope;
  Network get network => _network ?? Network(scope: _scope ??= NetworkScope());

  void cancel() {
    _scope?.close();
    _scope = null;
  }

  Future<List<CityMatch>> find(String city, {required String language}) async {
    final url = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': city.trim(),
      'language': language,
      'count': '10',
    });
    final data = object(
      decodeJson(await network.request(url, limit: 256 * 1024)),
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
    WeatherSource source = WeatherSource.fusion,
  }) async {
    final report = source.needsDistrict
        ? await _blend(place, source)
        : await _open(place, source.model!);
    return {
      'city': place.name,
      'latitude': place.latitude,
      'longitude': place.longitude,
      if (place.nearby) 'nearby': true,
      'sources': [source.key],
      ...report,
    };
  }

  Future<Json> _open(WeatherPlace place, String model) async {
    final url = Uri.https('api.open-meteo.com', '/v1/forecast', {
      ..._position(place),
      'models': model,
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
    return Forecast.read(data);
  }

  Future<Json> _blend(WeatherPlace place, WeatherSource source) async {
    final regional = _RegionalWeather(network, place, clock);
    final reports = <WeatherPart>[];
    Future<void> collect(WeatherSource provider, Future<Json> request) async {
      try {
        reports.add((source: provider, data: await request));
      } on Exception {
        // An unavailable provider must not discard a successful one.
      }
    }

    final pending = [
      if (source.usesOpenMeteo)
        collect(WeatherSource.openMeteo, _open(place, 'best_match')),
    ];
    final district = await regional.locate();
    if (district != null) {
      if (source != WeatherSource.weatherCn) {
        pending.add(collect(WeatherSource.xiaomi, regional.xiaomi(district)));
      }
      if (source != WeatherSource.xiaomi) {
        pending.add(
          collect(WeatherSource.weatherCn, regional.weatherCn(district.code)),
        );
      }
    }
    await Future.wait(pending);
    return WeatherFusion.merge(reports);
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

typedef _District = ({String name, String code});

class _RegionalWeather {
  const _RegionalWeather(this.network, this.place, this.clock);
  final Network network;
  final WeatherPlace place;
  final DateTime Function() clock;

  static const _timeout = Duration(seconds: 6);
  Future<Object?> _mi(String path, [String? district]) async {
    // Same public weather client parameters as the pinned Android app.
    final url = Uri.https('weatherapi.market.xiaomi.com', '/wtr-v3/$path', {
      'latitude': '${place.latitude}',
      'longitude': '${place.longitude}',
      'locale': 'zh_CN',
      if (district != null) ...{
        'locationKey': 'weathercn:$district',
        'isLocated': 'false',
        'isGlobal': 'false',
        'days': '7',
        'appKey': 'weather20151024',
        'sign': 'zUFJoAR2ZVrDy1vF3D07',
      },
    });
    final text = await network.request(
      url,
      timeout: _timeout,
      limit: 512 * 1024,
    );
    return decodeJson(text.trim());
  }

  Future<_District?> locate() async {
    try {
      final item = objects(await _mi('location/city/geo')).firstOrNull;
      if (item == null) return null;
      final area = RegExp(
        r'^weathercn:(101[0-9]{6})$',
      ).firstMatch(item.str('locationKey'));
      return area == null
          ? null
          : (name: item.str('name').trim(), code: area[1]!);
    } on Exception {
      return null;
    }
  }

  Future<Json> xiaomi(_District district) async {
    final response = object(await _mi('weather/all', district.code));
    return {
      ...XiaomiWeather.read(response),
      if (district.name.isNotEmpty) 'district': district.name,
    };
  }

  Future<Json> weatherCn(String district) async {
    Future<String> get(String path) => network.request(
      Uri.https('d1.weather.com.cn', '/$path/$district.html'),
      headers: const {'Referer': 'https://www.weather.com.cn/'},
      timeout: _timeout,
      limit: 256 * 1024,
    );
    // The index normally embeds dataSK. Fetch it separately only if missing.
    final index = await get('weather_index').onError<Exception>((_, _) => '');
    final embedded = ChinaWeather.assignment(index, 'dataSK');
    final conditions = embedded.isNotEmpty
        ? embedded
        : ChinaWeather.assignment(
            await get('sk_2d').onError<Exception>((_, _) => ''),
            'dataSK',
          );
    return ChinaWeather.read(index, conditions: conditions, now: clock());
  }
}
