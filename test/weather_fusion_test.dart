import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/forecast.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/weather.dart';
import 'package:xzitpocket/data/weather/alerts.dart';
import 'package:xzitpocket/data/weather/china.dart';
import 'package:xzitpocket/data/weather/fusion.dart';
import 'package:xzitpocket/data/weather/xiaomi.dart';
import 'package:xzitpocket/domain/values.dart';

const _index = r'''
var dataSK = {"weathercode":"d00","temp":"11.4","SD":"64%","WD":"东北风","time":"08:50","wse":"3km/h","njd":"21km","aqi":"42"};
var dataZS = {"zs":{"cy_name":"穿衣指数","cy_hint":"适宜","cy_des_s":"引号 \"和 } 不截断"}};
var alarmDZ = {"w":[{"w1":"城区","w2":"气象台","w5":"大风","w7":"蓝色","w8":"202612220842","w9":"注意防风（信息来源：市气象台！）"}]};
''';
const _open = '''
{"current":{"temperature_2m":12,"apparent_temperature":8,"weather_code":2,"time":"2026-12-22T09:00","is_day":1},
"utc_offset_seconds":28800,"hourly":{"time":["2026-12-22T09:00","2026-12-22T10:00"],
"weather_code":[2,3],"temperature_2m":[13,16],"dew_point_2m":[6,7],"precipitation_probability":[20,70]}}
''';
const _mi = {
  'current': {
    'weather': '10',
    'temperature': {'value': '55'},
    'feelsLike': {'value': '10'},
    'pubTime': '2026-12-22T08:45:00+08:00',
  },
  'forecastHourly': {
    'temperature': {
      'value': [14],
      'pubTime': '2026-12-22T02:00:00Z',
    },
    'weather': {
      'value': [0],
    },
    'wind': {
      'value': [
        {'speed': '21', 'direction': '280'},
      ],
    },
    'aqi': {
      'value': [54],
    },
  },
  'forecastDaily': {
    'temperature': {
      'value': [
        {'from': '14', 'to': '3'},
        {'from': '12', 'to': '2'},
      ],
    },
    'weather': {
      'value': [
        {'from': '00', 'to': '8'},
        {'from': '2', 'to': '4'},
      ],
    },
    'sunRiseSet': {
      'value': [
        {
          'from': '2026-12-22T07:05:00+08:00',
          'to': '2026-12-22T17:43:00+08:00',
        },
      ],
    },
  },
  'aqi': {'aqi': '53', 'co': '0.47', 'pm25': '28'},
  'alerts': [
    {
      'title': '市气象台',
      'type': '大风',
      'level': '蓝色',
      'pubTime': '2026-12-22T08:42:00+08:00',
    },
  ],
  'minutely': {
    'precipitation': {
      'pubTime': '2026-12-22T09:00:45+08:00',
      'value': [0, .24, null, .4],
    },
  },
};

class _Providers extends Network {
  final calls = <Uri>[];
  final absent = <String>{};
  String location = 'weathercn:101010100';
  Completer<String>? waitForLocation;
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    calls.add(url);
    expect(url.scheme, 'https');
    expect(method, 'GET');
    expect(body, isNull);
    expect(timeout.inSeconds, inInclusiveRange(1, 10));
    expect(limit, lessThanOrEqualTo(512 * 1024));
    if (absent.contains(url.host) || absent.contains(url.path)) {
      throw const FormatException('offline');
    }
    switch (url.path) {
      case '/wtr-v3/location/city/geo':
        return waitForLocation?.future ??
            Future.value(
              jsonEncode([
                {'locationKey': location, 'name': '城区'},
              ]),
            );
      case '/wtr-v3/weather/all':
        return jsonEncode(_mi);
      case '/weather_index/101010100.html':
      case '/sk_2d/101010100.html':
        expect(headers['Referer'], 'https://www.weather.com.cn/');
        expect(url.query, isEmpty);
        return _index;
      case '/v1/air-quality':
        return '{"current":{"us_aqi":190,"pm10":71,"us_aqi_pm10":134,"carbon_monoxide":900}}';
      case '/v1/forecast':
        return _open;
      default:
        throw StateError(url.path);
    }
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 22, 1);
  const place = WeatherPlace('示例市', 39.9, 116.4);
  late _Providers api;
  late WeatherService service;
  setUp(() {
    api = _Providers();
    service = WeatherService(api, () => now);
  });

  test(
    'three independent providers vote, align hour buckets and keep official AQI units',
    () async {
      final prefs = <String, dynamic>{};
      final feed = WeatherFeed(service, prefs, () => now, () {});
      expect(feed.source, WeatherSource.fusion);
      await feed.refresh(place, withAir: true);
      final snapshot = feed.current, view = ForecastWindow(feed.current, now);
      expect(snapshot['sources'], ['xiaomi', 'openmeteo', 'weathercn']);
      expect(snapshot['temp'], '12');
      expect(snapshot['feel'], 10);
      expect(snapshot['angle'], 45);
      expect(snapshot['condition'], '暴雨');
      expect(snapshot['visibility'], 21);
      expect(snapshot['humidity'], 64);
      expect(snapshot['dew'], 6);
      expect(snapshot['time'], '2026-12-22 08:45');
      expect(view.days.map((d) => d.str('date')), ['2026-12-22', '2026-12-23']);
      expect(view.today!['nightCondition'], '中雨');
      expect(view.today!['sunrise'], '07:05');
      expect(view.hours.map((h) => h.real('temp')), [13, 14]);
      expect(view.hours.first['probability'], 20);
      expect(view.hours.last['probability'], isNull);
      expect(view.hours.last['dew'], 7);
      expect(view.hours.last['wind'], 21);
      expect(view.air['aqi'], 53);
      expect(view.air['co'], 470);
      expect(view.air['pm10'], 71);
      expect(view.air['pm10Aqi'], isNull);
      expect(view.air['standard'], 'cn');
      expect(objects(snapshot['indices']).single['tip'], '引号 "和 } 不截断');
      final warning = objects(snapshot['alerts']).single;
      expect(warning['title'], '大风蓝色预警');
      expect(warning['publisher'], '市气象台');
      expect(warning['detail'], '注意防风');
      expect(warning['time'], '08:42');
      expect(api.calls, hasLength(5));
      expect(jsonEncode(snapshot), isNot(contains('appKey')));
    },
  );

  test(
    'weather.com.cn gets one district code, never a device location',
    () async {
      final feed = WeatherFeed(
        service,
        {'weatherSource': 'weathercn'},
        () => now,
        () {},
      );
      await feed.refresh(WeatherPlace.near([39.9412, 116.437]), withAir: true);
      expect(api.calls.map((u) => u.host), [
        'weatherapi.market.xiaomi.com',
        'd1.weather.com.cn',
      ]);
      expect(api.calls.first.queryParameters['longitude'], '116.4');
      expect(api.calls.last.queryParameters, isEmpty);
      expect(feed.current['condition'], '晴');
      expect(feed.current['temp'], '11');
      expect(feed.current['nearby'], isTrue);
      expect(feed.current['sources'], ['weathercn']);
      api.absent.add('/weather_index/101010100.html');
      await feed.refresh(place);
      expect(api.calls.last.path, '/sk_2d/101010100.html');
      expect(feed.current['temp'], '11');
    },
  );

  test(
    'a foreign location or invalid district never becomes a China Weather request',
    () async {
      api.location = 'weathercn:101010100/../bad';
      final result = await service.fetch(place);
      expect(result['sources'], ['openmeteo']);
      expect(api.calls, hasLength(2));
      expect(result['temp'], '12');
      api.absent.add('api.open-meteo.com');
      await expectLater(service.fetch(place), throwsFormatException);
    },
  );

  test(
    'Open-Meteo and Xiaomi outages leave a usable regional fallback',
    () async {
      api.absent.addAll(['api.open-meteo.com', '/wtr-v3/weather/all']);
      final r = await service.fetch(place);
      expect(r['sources'], ['weathercn']);
      expect(r['code'], 0);
      expect(r['temp'], '11');
      await expectLater(
        service.fetch(place, source: WeatherSource.xiaomi),
        throwsFormatException,
      );
    },
  );

  test(
    'old installations keep their existing recipient and retry after one foreground minute',
    () async {
      var clock = now;
      final prefs = <String, dynamic>{
        'forecast': {
          'city': 'A',
          'latitude': 10,
          'longitude': 20,
          'temp': '4',
          'model': 'best_match',
          'fetched': now
              .subtract(const Duration(hours: 25))
              .millisecondsSinceEpoch,
        },
        'refreshWeather': true,
      };
      final feed = WeatherFeed(service, prefs, () => clock, () {});
      expect(feed.current, isEmpty);
      expect(feed.place!.name, 'A');
      expect(feed.source, WeatherSource.openMeteo);
      api.absent.add('api.open-meteo.com');
      await feed.onToday();
      expect(api.calls.single.host, 'api.open-meteo.com');
      clock = now.add(const Duration(seconds: 59));
      await feed.onToday();
      expect(api.calls, hasLength(1));
      api.absent.clear();
      clock = now.add(const Duration(minutes: 1));
      await feed.onToday();
      expect(api.calls.map((u) => u.host), everyElement('api.open-meteo.com'));
      expect(feed.current['temp'], '12');
      expect(feed.currentSource, WeatherSource.openMeteo);
      expect(WeatherSource.fusion.options, hasLength(4));
    },
  );

  test(
    'changing providers invalidates an outstanding lookup while keeping later data',
    () async {
      api.waitForLocation = Completer();
      final feed = WeatherFeed(service, {}, () => now, () {});
      final old = feed.refresh(place);
      feed.choose(WeatherSource.openMeteo);
      await feed.refresh(const WeatherPlace('新地址', 1, 2));
      api.waitForLocation!.complete('[]');
      await old;
      expect(feed.place!.name, '新地址');
      expect(feed.currentSource, WeatherSource.openMeteo);
    },
  );

  test(
    'zero and prefixed codes survive and malformed script assignments stay inert',
    () {
      expect(chinaCondition('n00')['condition'], '晴');
      expect(chinaCondition('d01')['code'], 2);
      expect(chinaCondition(''), isEmpty);
      expect(ChinaWeather.assignment('var dataSK2={"a":1}', 'dataSK'), isEmpty);
      expect(
        ChinaWeather.assignment('var dataSK = function(){return {}}', 'dataSK'),
        isEmpty,
      );
      expect(
        ChinaWeather.assignment('var dataSK = {"value":1e500}', 'dataSK'),
        isEmpty,
      );
      expect(ChinaWeather.assignment('var dataSK = {', 'dataSK'), isEmpty);
      expect(() => WeatherFusion.merge([]), throwsFormatException);
    },
  );

  test(
    'rain window expires in local minutes without inventing zero samples',
    () {
      final snapshot = XiaomiWeather.read(_mi);
      expect(ForecastWindow(snapshot, now).nowcast, [0, .24, null, .4]);
      expect(
        ForecastWindow(snapshot, now.add(const Duration(minutes: 2))).nowcast,
        [null, .4],
      );
      expect(
        ForecastWindow(snapshot, now.add(const Duration(minutes: 4))).nowcast,
        isEmpty,
      );
    },
  );

  test(
    'alerts are severity sorted, same local clock on different dates stays distinct',
    () {
      Json notice(String level, int day) => {
        'title': '城区',
        'type': '大风',
        'level': level,
        'detail': '气象台2026年12月$day日08时20分发布大风$level预警信号，请注意。',
      };
      final alerts = WeatherAlerts.merge([
        notice('蓝色', 22),
        notice('红色', 22),
        notice('蓝色', 21),
        notice('蓝色', 22),
      ]);
      expect(alerts.map((e) => e['level']), ['红色', '蓝色', '蓝色']);
      expect(alerts.first['title'], '大风红色预警');
      expect(alerts.first['time'], '08:20');
    },
  );
}
