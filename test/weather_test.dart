import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/forecast.dart';
import 'package:xzitpocket/data/weather.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/ui/weather.dart';
import 'weather_fixture.dart';

class _Stub extends Network {
  final requests = <Uri>[];
  final replies = <Completer<String>>[];
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) {
    expect(body, isNull);
    expect(headers, isEmpty);
    requests.add(url);
    final reply = Completer<String>();
    replies.add(reply);
    return reply.future;
  }
}

void main() {
  test(
    'air quality keeps provider indices separate from the concentrations',
    () {
      final air = Forecast.air({
        'current': {
          'us_aqi': 152,
          'us_aqi_pm2_5': 152,
          'pm2_5': 58.3,
          'us_aqi_carbon_monoxide': 16,
          'carbon_monoxide': 3392,
        },
      });
      expect(air['aqi'], 152);
      expect(air['pm25'], 58.3);
      expect(air['pm25Aqi'], 152);
      expect(air['co'], 3392);
      expect(air['coAqi'], 16);
      expect(air.containsKey('o3Aqi'), isFalse);
    },
  );
  test(
    'local sunrise, sunset and stale cache are independent of the phone timezone',
    () {
      final data = sampleWeather();
      final saved = jsonEncode(data);
      ForecastWindow at(int hour, int minute) =>
          ForecastWindow(data, DateTime.utc(2026, 12, 21, hour - 8, minute));
      expect(at(7, 11).isNight(), isTrue);
      expect(at(7, 12).isNight(), isFalse);
      expect(at(17, 23).isNight(), isFalse);
      expect(at(17, 24).isNight(), isTrue);
      expect(at(19, 14).showObservation, isFalse);
      expect(at(19, 15).showObservation, isTrue);
      expect(at(19, 15).rainfall, hasLength(8));
      expect(at(19, 30).rainfall, hasLength(7));
      final next = at(24, 0);
      expect(next.today!['date'], '2026-12-22');
      expect(next.days, hasLength(6));
      expect(next.showObservation, isFalse);
      expect(next.hours, hasLength(19));
      expect(next.air['hours'], hasLength(19));
      expect(next.rainfall, isEmpty);
      expect(at(31, 12).isNight(), isFalse);
      final stale = at(200, 0);
      expect(stale.days, isEmpty);
      expect(stale.hours, isEmpty);
      expect(stale.air['hours'], isEmpty);
      expect(stale.isNight(), isTrue);
      expect(jsonEncode(data), saved);
    },
  );

  test(
    'named zones adjust UTC offsets across daylight saving with a safe offset fallback',
    () {
      final place = {'timezone': 'America/New_York', 'utcOffset': -18000};
      final t = DateTime.utc(2026, 3, 8, 7);
      expect(
        ForecastWindow.localTime(
          place,
          t.subtract(const Duration(minutes: 1)),
        ).hour,
        1,
      );
      expect(ForecastWindow.localTime(place, t).hour, 3);
      place['timezone'] = 'Example/Unavailable';
      expect(ForecastWindow.localTime(place, t).hour, 2);
      place['utcOffset'] = 99999999;
      expect(ForecastWindow.localTime(place, t), t);
    },
  );

  final sample = jsonEncode({
    'current': {
      'temperature_2m': 12.8,
      'weather_code': 0,
      'is_day': 0,
      'time': '2026-12-21T22:00',
    },
    'daily': {
      'time': ['2026-12-21', '2026-12-22'],
      'weather_code': [56, 85],
      'temperature_2m_min': [5.0, null],
      'temperature_2m_max': [15.3],
    },
  });
  test(
    'normalizes optional observations, city clock and partial columns without shifting samples',
    () {
      final report = Forecast.read({
        'current': {
          'time': '2026-12-21T19:30',
          'temperature_2m': 0,
          'weather_code': 2,
          'visibility': 18660,
          'relative_humidity_2m': -1,
        },
        'utc_offset_seconds': 28800,
        'hourly': {
          'time': ['2026-12-21T19:00', '2026-12-21T20:00', '2026-12-21T21:00'],
          'temperature_2m': [10, null, 13],
          'weather_code': [2, 1, 3],
          'wind_speed_10m': [12.1],
        },
        'daily': {
          'time': ['2026-12-21', '2026-12-22'],
          'weather_code': [2, 1],
          'temperature_2m_min': [4, 16],
          'temperature_2m_max': [12, 3],
          'sunrise': ['2026-12-21T07:42'],
          'sunset': ['bad'],
        },
        'minutely_15': {
          'time': [
            '2026-12-21T19:30',
            '2026-12-21T19:45',
            '2026-12-21T20:00',
            '2026-12-21T20:15',
          ],
          'precipitation': [6.7, null, 0, .5],
        },
      });
      expect(report['temp'], '0');
      expect(report['visibility'], 18.66);
      expect(report['humidity'], isNull);
      expect(report['utcOffset'], 28800);
      final hours = objects(report['hours']);
      expect(hours.map((h) => h['temp']), [10, 13]);
      expect(hours.last['wind'], isNull);
      expect(hours.last['time'], '2026-12-21T21:00');
      expect(objects(report['days']).single['sunrise'], '07:42');
      expect(objects(report['days']).single['sunset'], isNull);
      expect(objects(report['rainfall']).map((r) => r['rain']), [null, 0, .5]);
    },
  );

  test('rejects missing, malformed and nonfinite platform fixes', () {
    for (final raw in [
      null,
      [],
      ['0', 12],
      [double.nan, 1],
      [12, double.infinity],
      [0, 180.01],
      [-91, 100],
    ]) {
      expect(() => WeatherPlace.near(raw), throwsFormatException);
    }
    final saved = WeatherPlace.read({
      'city': 'near',
      'latitude': 39.9123,
      'longitude': 116.4578,
      'nearby': true,
    })!;
    expect([saved.latitude, saved.longitude], [39.9, 116.5]);
  });

  const place = WeatherPlace('A', 30, 120);
  const other = WeatherPlace('B', 28, 110);
  late _Stub api;
  late Json prefs;
  late DateTime now;
  late int saved;
  late WeatherFeed feed;
  setUp(() {
    now = DateTime(2026, 12, 21, 12);
    prefs = {
      'forecast': {'city': 'A', 'latitude': 30, 'longitude': 120, 'temp': '4'},
    };
    saved = 0;
    api = _Stub();
    feed = WeatherFeed(WeatherService(api), prefs, () => now, () => saved++);
  });
  test(
    'models select a real API source without changing the city or granting automatic refresh',
    () async {
      prefs['weatherSource'] = 'unknown';
      expect(feed.source, WeatherSource.openMeteo);
      for (final source in WeatherSource.values.where((s) => s.model != null)) {
        feed.choose(source);
        final requests = api.requests.length;
        await feed.onToday();
        expect(api.requests, hasLength(requests));
        final fetch = feed.refresh(place);
        expect(api.requests.last.queryParameters['models'], source.model);
        api.replies.last.complete(sample);
        await fetch;
        expect(feed.currentSource, source);
        expect(feed.place!.name, place.name);
      }
    },
  );
  test(
    'a changed source keeps the old label until a successful refresh and rejects old replies',
    () async {
      prefs['refreshWeather'] = true;
      final one = feed.onToday();
      api.replies.single.complete(sample);
      await one;
      feed.choose(WeatherSource.cma);
      final two = feed.onToday();
      feed.choose(WeatherSource.ecmwf);
      final three = feed.onToday();
      expect(api.requests, hasLength(3));
      expect(feed.currentSource, WeatherSource.openMeteo);
      api.replies[2].complete(sample);
      await three;
      api.replies[1].complete(sample);
      await two;
      await feed.onToday();
      expect(api.requests, hasLength(3));
      expect(feed.currentSource, WeatherSource.ecmwf);
      feed.clear();
      expect(feed.current, isEmpty);
      expect(feed.source, WeatherSource.ecmwf);
    },
  );
  test(
    '#35 refresh is opt-in, throttled and coalesced; disabled weather makes no requests',
    () async {
      await feed.onToday();
      expect(api.requests, isEmpty);
      prefs['refreshWeather'] = true;
      final first = feed.onToday();
      await feed.onToday();
      expect(api.requests, hasLength(1));
      expect(api.requests.single.queryParameters.containsKey('city'), isFalse);
      api.replies.single.complete(sample);
      await first;
      expect(feed.current['temp'], '13');
      expect(feed.current['night'], isTrue);
      expect(WeatherService.dailyForecast(feed.current), hasLength(1));
      expect(iconFor(0, night: true), 'sunny_night');
      expect(iconFor(56), 'ice_rain');
      expect(iconFor(85), 'light_snow');
      now = now.add(const Duration(minutes: 14));
      await feed.onToday();
      expect(api.requests, hasLength(1));
      now = now.add(const Duration(minutes: 1));
      final second = feed.onToday();
      api.replies.last.complete('{"current":{}}');
      await second;
      expect(feed.current['temp'], '13');
      expect(saved, 1);
      prefs['weather'] = false;
      await feed.onToday();
      expect(api.requests, hasLength(2));
    },
  );
  test(
    'failed automatic lookups wait, manual retry bypasses the interval and air recovers',
    () async {
      prefs['refreshWeather'] = true;
      final failed = feed.onToday();
      api.replies.single.completeError(const FormatException('offline'));
      await failed;
      now = now.add(const Duration(seconds: 59));
      await feed.onToday();
      expect(api.requests, hasLength(1));
      final manual = feed.refresh(place, withAir: true);
      api.replies[1].completeError(const FormatException('no air'));
      api.replies[2].complete(sample);
      await manual;
      expect(feed.current['air'], isNull);
      now = now.add(const Duration(minutes: 15));
      final recovery = feed.onToday();
      expect(api.requests, hasLength(5));
      api.replies[3].complete('{"current":{"us_aqi":33}}');
      api.replies[4].complete(sample);
      await recovery;
      expect(object(feed.current['air'])['aqi'], 33);
      now = now.subtract(const Duration(hours: 2));
      final adjusted = feed.onToday();
      expect(api.requests, hasLength(7));
      api.replies[5].complete('{}');
      api.replies[6].complete(sample);
      await adjusted;
    },
  );
  test(
    'clearing or changing city invalidates previous in-flight completions',
    () async {
      final old = feed.refresh(place);
      final fresh = feed.refresh(other);
      api.replies.last.complete(sample);
      await fresh;
      api.replies.first.complete(sample);
      await old;
      expect(feed.place?.name, 'B');
      expect(saved, 1);
      final lateAnswer = feed.refresh(place);
      feed.clear();
      api.replies.last.complete(sample);
      await lateAnswer;
      expect(feed.place, isNull);
      expect(saved, 2);
    },
  );
  test(
    'coordinates are coarse before requests and storage; an air service error preserves weather',
    () async {
      final action = feed.refresh(
        WeatherPlace.near([39.91234, 116.43214]),
        withAir: true,
      );
      expect(api.requests, hasLength(2));
      for (final uri in api.requests) {
        expect(uri.queryParameters['latitude'], '39.9');
        expect(uri.queryParameters['longitude'], '116.4');
        expect(uri.queryParameters.containsKey('city'), isFalse);
      }
      api.replies.first.completeError(const FormatException('air'));
      api.replies.last.complete(sample);
      await action;
      expect(feed.current['temp'], '13');
      expect(feed.current['air'], isNull);
      expect(feed.place?.nearby, isTrue);
      expect(jsonEncode(prefs), isNot(contains('39.91234')));
    },
  );

  test(
    'automatic refresh never cancels manual selection and late air cannot restore a cleared city',
    () async {
      prefs['refreshWeather'] = true;
      final action = feed.refresh(other, withAir: true);
      await feed.onToday();
      expect(api.requests, hasLength(2));
      api.replies.last.complete(sample);
      await Future<void>.delayed(Duration.zero);
      expect(feed.place?.name, 'B');
      feed.clear();
      api.replies.first.complete('{"current":{"us_aqi":43}}');
      await action;
      expect(feed.current, isEmpty);
    },
  );
  test('a city without coordinates is not silently mapped to 0,0', () async {
    final result = feed.service.find('City', language: 'en');
    api.replies.single.complete(
      jsonEncode({
        'results': [
          {'name': 'Unknown'},
          {'name': 'North', 'latitude': 91, 'longitude': 0},
          {
            'name': 'City',
            'latitude': 15,
            'longitude': 14,
            'admin1': 'City',
            'country': 'Country',
          },
        ],
      }),
    );
    expect((await result).single.label, 'City Country');
  });
}
