import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/weather.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/weather.dart';

import 'support.dart';
import 'weather_fixture.dart';

class _Location extends Device {
  int calls = 0;
  bool denied = false;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method != 'weatherLocation') throw StateError(method);
    calls++;
    if (denied) throw PlatformException(code: 'DENIED');
    return [39.9488, 116.4205] as T;
  }
}

class _Forecast extends WeatherService {
  final calls = <WeatherPlace>[];
  bool fail = false;
  Completer<void>? pending;
  @override
  Future<Json> fetch(
    WeatherPlace place, {
    WeatherSource source = WeatherSource.openMeteo,
  }) async {
    calls.add(place);
    await pending?.future;
    if (fail) throw const FormatException();
    return {
      ...sampleWeather(),
      'city': place.name,
      'nearby': place.nearby,
      'latitude': place.latitude,
      'longitude': place.longitude,
    }..remove('air');
  }

  @override
  Future<Json> air(WeatherPlace place) async => object(sampleWeather()['air']);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Strings.load();
  });
  for (final split in [false, true]) {
    testWidgets(
      'visible Today refresh interval, background and covered routes (split=$split)',
      (t) async {
        setup(t, Size(split ? 1220 : 390, 844));
        final api = _Forecast();
        final native = _Location();
        var now = monday;
        final m = AppModel(
          clock: () => now,
          device: native,
          weatherService: api,
          persistent: false,
          preferences: {
            'onboarded': true,
            'refreshWeather': true,
            'tab': split ? 1 : 0,
            'forecast': {
              ...sampleWeather(),
              'nearby': true,
              'fetched': now.millisecondsSinceEpoch,
            },
          },
        );
        addTearDown(m.dispose);
        final binding = t.binding;
        addTearDown(
          () =>
              binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await show(t, m, const Home());
        await t.pumpAndSettle();
        Future<void> advance(int minutes) async {
          now = now.add(Duration(minutes: minutes));
          await t.pump(const Duration(minutes: 1));
          await t.pumpAndSettle();
        }

        await advance(14);
        expect(api.calls, isEmpty);
        await advance(1);
        expect(api.calls, hasLength(1));
        final navigator = Navigator.of(t.element(find.byType(Home)));
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('cover')),
          ),
        );
        await t.pumpAndSettle();
        await advance(15);
        expect(api.calls, hasLength(1));
        navigator.pop();
        await t.pumpAndSettle();
        expect(api.calls, hasLength(2));
        binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await advance(15);
        expect(api.calls, hasLength(2));
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(api.calls, hasLength(3));
        expect(native.calls, 0);
        m.put('refreshWeather', false);
        await advance(15);
        expect(api.calls, hasLength(3));
        await close(t);
      },
    );
  }
  Future<void> setupPage(
    WidgetTester t,
    AppModel model, {
    Size size = const Size(360, 780),
    double scale = 1,
    bool fromHome = false,
  }) async {
    setup(t, size);
    final platform = t.binding.platformDispatcher;
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    await show(t, model, WeatherPage(fromHome: fromHome), scale: scale);
    await t.pumpAndSettle();
  }

  testWidgets(
    'weather updates at the local minute and on resume without refreshing over the network',
    (t) async {
      var clock = DateTime.utc(2026, 12, 21, 9, 23, 58);
      final api = _Forecast();
      final m = AppModel(
        clock: () => clock,
        weatherService: api,
        persistent: false,
        preferences: {'forecast': sampleWeather()},
      );
      addTearDown(m.dispose);
      final binding = t.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      await setupPage(t, m);
      Brightness theme() =>
          Theme.of(t.element(find.text('北京').first)).brightness;
      expect(theme(), Brightness.light);
      clock = DateTime.utc(2026, 12, 21, 9, 24);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(theme(), Brightness.dark);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      clock = DateTime.utc(2026, 12, 21, 23, 12);
      await t.pump(const Duration(minutes: 1));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(theme(), Brightness.light);
      expect(find.text('更新于 2026-12-21 19:15'), findsOneWidget);
      expect(find.text('最高 17° 最低 7°'), findsOneWidget);
      expect(find.text('逐小时预报'), findsOneWidget);
      expect(find.text('现在'), findsNothing);
      expect(find.text('预计两小时内有降水'), findsNothing);
      expect(api.calls, isEmpty);
      await close(t);
    },
  );

  testWidgets(
    'weather icon on Today follows sunset while the screen stays open',
    (t) async {
      setup(t, const Size(390, 844));
      var clock = DateTime.utc(2026, 12, 21, 9, 23, 58);
      final m = AppModel(
        clock: () => clock,
        persistent: false,
        preferences: {'onboarded': true, 'tab': 0, 'forecast': sampleWeather()},
      );
      addTearDown(m.dispose);
      await show(t, m, const Home());
      await t.pumpAndSettle();
      Finder photo(String name) => find.descendant(
        of: find.byType(WeatherBadge),
        matching: find.image(AssetImage('assets/images/icon_$name.webp')),
      );
      expect(photo('cloudy'), findsWidgets);
      expect(find.text('12°C 多云 16°/6°'), findsWidgets);
      clock = DateTime.utc(2026, 12, 21, 9, 24);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(photo('cloudy_night'), findsWidgets);
      expect(photo('cloudy'), findsNothing);
      await close(t);
    },
  );

  final date = DateTime.utc(2026, 12, 21, 11, 15);
  testWidgets(
    'Today adds rain at 30 percent and the week toolbar shows only temperature',
    (t) async {
      setup(t, const Size(390, 844));
      final f = sampleWeather();
      f['days'][0]['probability'] = 29;
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': f},
      );
      addTearDown(m.dispose);
      await show(
        t,
        m,
        Scaffold(
          body: Column(
            children: [
              WeatherBadge(now: date),
              WeatherBadge(now: date, compact: true),
            ],
          ),
        ),
      );
      expect(find.text('12°C 多云 16°/6°'), findsOneWidget);
      expect(find.byType(NexioIcon), findsOneWidget);
      final title = t.widget<Text>(find.text('12°'));
      expect(title.style!.fontSize, 17);
      expect(title.style!.fontWeight, FontWeight.w500);
      final changed = sampleWeather();
      changed['days'][0]['probability'] = 30;
      m.put('forecast', changed);
      await t.pump();
      expect(find.text('12°C 多云 16°/6° 降水 30%'), findsOneWidget);
      await close(t);
    },
  );

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.text(label).first);
    await t.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester t, String label) async {
    await t.scrollUntilVisible(
      find.text(label),
      230,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 28,
    );
    await t.pumpAndSettle();
  }

  Json advisoryWeather() => {
    ...sampleWeather(),
    'model': 'fusion',
    'condition': '暴雨',
    'sources': ['xiaomi', 'openmeteo', 'weathercn'],
    'alerts': [
      {
        'title': '大风蓝色预警',
        'kind': '大风',
        'level': '蓝色',
        'time': '18:32',
        'publisher': '示例市气象台',
        'detail': '预计今晚会有六到七级大风，请注意出行安全。' * 8,
      },
      {'title': '大雾预警', 'kind': '大雾', 'detail': '能见度低。'},
    ],
    'nowcast': {
      'time': '2026-12-21T19:15',
      'detail': '预计十分钟后有小雨',
      'values': [0, .2, .4, .6, .3, null],
    },
    'indices': [
      for (int i = 0; i < 10; i++)
        {'name': '出行指数$i', 'level': '不宜', 'tip': '出行带伞，远离临时建筑。' * 4},
    ],
    'air': {
      'standard': 'cn',
      'aqi': 128,
      'pm25': 84,
      'co': 900,
      'primary': 'PM2.5',
    },
  };

  for (final (width, scale, temp) in [
    (360.0, 1.0, '12'),
    (320.0, 2.0, '-26'),
  ]) {
    testWidgets(
      'week header fits temperature and warning at $width and $scale',
      (t) async {
        setup(t, Size(width, 780));
        final m = fixture();
        addTearDown(m.dispose);
        m.prefs.addAll({
          'tab': 1,
          'weather': true,
          'forecast': advisoryWeather()..['temp'] = temp,
        });
        await show(t, m, const Home(), scale: scale);
        await t.pumpAndSettle();
        final value = find.text('$temp°').hitTestable();
        final badge = find.text('大风').hitTestable();
        expect(value, findsOneWidget);
        expect(badge, findsOneWidget);
        expect(
          t.getTopRight(value).dx - t.getTopLeft(value).dx,
          greaterThan(15),
        );
        expect(t.getTopRight(value).dx, lessThan(t.getTopLeft(badge).dx));
        expect(
          t.getTopRight(badge).dx,
          lessThan(t.getTopLeft(find.text('第1周').hitTestable()).dx),
        );
        expect(t.takeException(), isNull);
        await close(t);
      },
    );
  }

  testWidgets(
    'long advisories expand independently and keep the publication source',
    (t) async {
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': advisoryWeather()},
      );
      addTearDown(m.dispose);
      await setupPage(t, m);
      expect(find.text('暴雨'), findsOneWidget);
      expect(find.text('大风蓝色预警'), findsOneWidget);
      expect(find.text('18:32 发布'), findsOneWidget);
      expect(find.text('来源 示例市气象台'), findsOneWidget);
      expect(find.text('大雾预警'), findsOneWidget);
      expect(find.text('展开全文'), findsOneWidget);
      final body = find.textContaining('预计今晚');
      expect(t.widget<Text>(body).maxLines, 4);
      await tap(t, '展开全文');
      expect(t.widget<Text>(body).maxLines, isNull);
      await tap(t, '收起');
      expect(t.widget<Text>(body).maxLines, 4);
      await reveal(t, '预计十分钟后有小雨');
      expect(find.text('1小时后'), findsOneWidget);
      expect(find.text('2小时后'), findsOneWidget);
      expect(find.text('毫米 / 15 分钟'), findsNothing);
      await reveal(t, '生活指数');
      expect(find.text('出行指数7'), findsOneWidget);
      expect(find.text('出行指数8'), findsNothing);
      await reveal(t, '出行指数7');
      await tap(t, '出行指数7');
      expect(find.text('出行指数7'), findsNWidgets(2));
      await t.tap(find.byTooltip('关闭'));
      await t.pumpAndSettle();
      await reveal(t, '小米天气 Open-Meteo 中国天气网');
      expect(find.text('多家源加权融合，温度取中位数'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'Chinese AQI includes guidance, concentration-only reports never claim an AQI',
    (t) async {
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': advisoryWeather()},
      );
      addTearDown(m.dispose);
      await setupPage(t, m);
      await tap(t, '空气 128 轻度污染');
      expect(find.text('敏感人群少在外面久待'), findsOneWidget);
      expect(find.text('0.9'), findsOneWidget);
      expect(find.textContaining('首要污染物 PM2.5'), findsOneWidget);
      expect(find.textContaining('中国 AQI'), findsOneWidget);
      expect(find.textContaining('美国 AQI'), findsNothing);
      await t.tap(find.byTooltip('关闭'));
      await t.pumpAndSettle();
      m.put('forecast', advisoryWeather()..['air'] = {'pm25': 23});
      await t.pumpAndSettle();
      await tap(t, '空气质量');
      expect(find.text('数据源没有给 AQI，只列浓度'), findsOneWidget);
      expect(find.text('23'), findsOneWidget);
      expect(find.textContaining('美国 AQI'), findsNothing);
      expect(find.textContaining('中国 AQI'), findsNothing);
      await close(t);
    },
  );

  testWidgets('dry minute samples suppress both precipitation charts', (
    t,
  ) async {
    final f = advisoryWeather();
    f['nowcast']['values'] = [.1, 0, null];
    final m = AppModel(
      clock: () => date,
      persistent: false,
      preferences: {'forecast': f},
    );
    addTearDown(m.dispose);
    await setupPage(t, m);
    await reveal(t, '24 小时预报');
    expect(find.text('1小时后'), findsNothing);
    expect(find.text('预计十分钟后有小雨'), findsNothing);
    expect(find.text('毫米 / 15 分钟'), findsNothing);
    await close(t);
  });

  testWidgets(
    'home entry waits for authorization, network retry does not relocalize',
    (t) async {
      final api = _Forecast()..fail = true;
      final device = _Location();
      final m = AppModel(
        clock: () => date,
        persistent: false,
        weatherService: api,
        device: device,
      );
      addTearDown(m.dispose);
      await setupPage(t, m, fromHome: true);
      expect(device.calls, 0);
      expect(api.calls, isEmpty);
      expect(find.textContaining('小米天气 / Open-Meteo / 中国天气网'), findsWidgets);
      await tap(t, '确定');
      expect(device.calls, 1);
      expect(m.weather.place, isNull);
      expect(find.text('天气没拿到'), findsOneWidget);
      expect(find.text('网络或数据源抽风了，再试一次'), findsOneWidget);
      expect(find.text('暂无天气数据'), findsNothing);
      api.fail = false;
      await tap(t, '网络或数据源抽风了，再试一次');
      expect(device.calls, 1);
      expect(api.calls, hasLength(2));
      expect(api.calls.first, same(api.calls.last));
      expect(m.weather.place!.nearby, isTrue);
      expect(find.text('清除城市和天气数据'), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'an expired area keeps one full-width status card throughout a retry',
    (t) async {
      final api = _Forecast()..pending = Completer<void>();
      final device = _Location();
      final m = AppModel(
        clock: () => date,
        persistent: false,
        device: device,
        weatherService: api,
        preferences: {
          'forecast': {...sampleWeather(), 'fetched': 0},
        },
      );
      addTearDown(m.dispose);
      await setupPage(
        t,
        m,
        size: const Size(320, 640),
        scale: 1.65,
        fromHome: true,
      );
      expect(find.text('正在获取天气…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tap(t, '正在获取天气…');
      expect(api.calls, hasLength(1));
      api.fail = true;
      api.pending!.complete();
      await t.pumpAndSettle();
      final title = find.text('天气没拿到');
      expect(title, findsOneWidget);
      final hint = find.text('网络或数据源抽风了，再试一次');
      expect(
        t.getTopLeft(hint).dy - t.getBottomLeft(title).dy,
        closeTo(6, .01),
      );
      expect(t.getCenter(title).dx, closeTo(160, .01));
      expect(t.takeException(), isNull);
      api.fail = false;
      // The padding on the far side of the card retries as well.
      await t.tapAt(Offset(289, t.getCenter(title).dy));
      await t.pumpAndSettle();
      expect(api.calls, hasLength(2));
      expect(device.calls, 0);
      expect(title, findsNothing);
      expect(m.weather.current, isNotEmpty);
      await close(t);
    },
  );

  testWidgets('a previous network error cannot leave a retry without a city', (
    t,
  ) async {
    final m = AppModel(
      clock: () => date,
      persistent: false,
      weatherService: _Forecast(),
    );
    addTearDown(m.dispose);
    m.weather.report(WeatherIssue.network);
    await setupPage(t, m);
    expect(find.text('天气没拿到'), findsNothing);
    await tap(t, '暂无天气数据');
    expect(find.byType(EditableText), findsOneWidget);
    await close(t);
  });

  testWidgets('a failed refresh keeps the cached forecast and its actions', (
    t,
  ) async {
    final api = _Forecast()..fail = true;
    final m = AppModel(
      clock: () => date,
      persistent: false,
      weatherService: api,
      preferences: {'forecast': sampleWeather()},
    );
    addTearDown(m.dispose);
    await setupPage(t, m, fromHome: true);
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(find.text('天气服务暂不可用，已保留上次结果'), findsOneWidget);
    expect(find.text('天气没拿到'), findsNothing);
    expect(m.weather.current, isNotEmpty);
    api.fail = false;
    await t.tap(find.byTooltip('刷新'));
    await t.pumpAndSettle();
    expect(api.calls, hasLength(2));
    expect(find.text('天气服务暂不可用，已保留上次结果'), findsNothing);
    await close(t);
  });

  testWidgets(
    'changing services needs agreement before an existing area is reused',
    (t) async {
      setup(t, const Size(360, 780));
      final api = _Forecast();
      final m = AppModel(
        clock: () => date,
        persistent: false,
        weatherService: api,
        preferences: {'forecast': sampleWeather()},
      );
      addTearDown(m.dispose);
      await show(
        t,
        m,
        Scaffold(
          body: Builder(
            builder: (c) => NexioButton(
              '切换',
              onPressed: () =>
                  chooseWeatherSource(c, m.weather, WeatherSource.fusion),
            ),
          ),
        ),
      );
      await tap(t, '切换');
      await tap(t, '取消');
      expect(m.weather.source, WeatherSource.openMeteo);
      await tap(t, '切换');
      await tap(t, '确定');
      expect(m.weather.source, WeatherSource.fusion);
      expect(m.weather.currentSource, WeatherSource.openMeteo);
      expect(api.calls, isEmpty);
      await close(t);
    },
  );

  testWidgets(
    'no device request without consent, denial keeps city selection, refresh reuses rounded area',
    (t) async {
      final api = _Forecast(), device = _Location();
      final m = AppModel(
        clock: () => date,
        device: device,
        weatherService: api,
        persistent: false,
      );
      await setupPage(t, m);
      expect(device.calls, 0);
      await tap(t, '使用大致位置');
      await tap(t, '取消');
      expect(device.calls, 0);
      expect(api.calls, isEmpty);
      device.denied = true;
      await tap(t, '使用大致位置');
      await tap(t, '确定');
      expect(device.calls, 1);
      expect(api.calls, isEmpty);
      expect(find.text('未获定位权限，可手动选择城市'), findsOneWidget);
      expect(find.text('选择城市'), findsOneWidget);
      device.denied = false;
      await tap(t, '使用大致位置');
      await tap(t, '确定');
      expect(device.calls, 2);
      expect(m.weather.place!.nearby, isTrue);
      expect(api.calls.single.latitude, 39.9);
      expect(api.calls.single.longitude, 116.4);
      await t.tap(find.byTooltip('刷新'));
      await t.pumpAndSettle();
      expect(api.calls, hasLength(2));
      expect(device.calls, 2);
      await reveal(t, '清除城市和天气数据');
      await tap(t, '清除城市和天气数据');
      expect(m.weather.place, isNull);
      expect(m.prefs.containsKey('forecast'), isFalse);
      await close(t);
    },
  );

  testWidgets(
    'interacting with AQI, day and metric sheets preserves forecast and scroll position',
    (t) async {
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': sampleWeather()},
      );
      await setupPage(t, m);
      expect(find.text('更新于 19:15'), findsOneWidget);
      await tap(t, '空气 36 优');
      expect(find.text('36'), findsWidgets);
      expect(find.text('CO'), findsOneWidget);
      expect(find.text('19:00 36'), findsOneWidget);
      expect(find.text('0.9'), findsOneWidget);
      expect(find.text('最高 59 最低 36'), findsOneWidget);
      final plot = find.byKey(const ValueKey('weather-plot-aqi'));
      final finger = await t.startGesture(t.getCenter(plot));
      await t.pump();
      expect(find.text('07:00 48'), findsOneWidget);
      await finger.moveTo(t.getBottomRight(plot) - const Offset(1, 50));
      await t.pump();
      expect(find.text('18:00 59'), findsOneWidget);
      await finger.up();
      await t.pumpAndSettle();
      Future<void> dismiss() async {
        await t.tap(find.byTooltip('关闭'));
        await t.pumpAndSettle();
      }

      await dismiss();
      await reveal(t, '查看更多信息');
      await tap(t, '查看更多信息');
      expect(find.text('每日详情'), findsOneWidget);
      expect(find.text('降水概率 60%'), findsOneWidget);
      await dismiss();
      for (final (metric, title) in [
        ('紫外线', '紫外线走势'),
        ('湿度', '湿度走势'),
        ('露点', '露点走势'),
        ('体感', '体感走势'),
        ('东北风', '风走势'),
        ('气压', '气压走势'),
        ('能见度', '能见度走势'),
        ('日落', '日出 / 日落走势'),
      ]) {
        await reveal(t, metric);
        await tap(t, metric);
        expect(find.text(title), findsOneWidget);
        switch (metric) {
          case '湿度':
            expect(find.text('100%'), findsWidgets);
            expect(find.text('0%'), findsWidgets);
          case '气压':
            expect(find.text('1013hPa'), findsOneWidget);
          case '日落':
            expect(find.text('已日落'), findsWidgets);
            expect(find.text('07:12 → 17:24'), findsNWidgets(7));
          case '紫外线':
            expect(find.text('较弱，无需防晒'), findsWidgets);
        }
        await dismiss();
        expect(t.takeException(), isNull);
      }
      expect(m.weather.place?.name, '北京');
      await close(t);
    },
  );

  testWidgets(
    'precipitation follows WMO codes even at zero mm, freezes with a sheet and fades on scroll',
    (t) async {
      setup(t, const Size(390, 844));
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': sampleWeather()..['code'] = 61},
      );
      addTearDown(m.dispose);
      final binding = t.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      await show(t, m, const WeatherPage());
      final rain = find.byKey(const ValueKey('weather-rain'));
      final ice = find.byKey(const ValueKey('weather-ice'));
      final flow = t.widget<NexioFlowBackground>(
        find.byType(NexioFlowBackground),
      );
      final clock = flow.seconds;
      await t.pump();
      await t.pump(const Duration(milliseconds: 68));
      expect(rain, findsOneWidget);
      expect(ice, findsNothing);
      expect(clock.value, greaterThan(0));
      await tap(t, '空气 36 优');
      final stopped = clock.value;
      await t.pump(const Duration(seconds: 2));
      expect(clock.value, stopped);
      expect(binding.hasScheduledFrame, isFalse);
      await t.tap(find.byTooltip('关闭'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 60));
      expect(clock.value, greaterThan(stopped));

      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final paused = clock.value;
      await t.pump(const Duration(seconds: 3));
      expect(clock.value, paused);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      await t.pump(const Duration(milliseconds: 32));
      expect(clock.value - paused, closeTo(.032, .01));
      await t.drag(find.text('北京').first, const Offset(0, -550));
      await t.pump();
      expect(rain, findsNothing);
      for (final code in [71, 66, 95, 45]) {
        m.put('forecast', sampleWeather()..['code'] = code);
        await t.pump();
        expect(ice, code == 71 || code == 66 ? findsOneWidget : findsNothing);
      }
      final scroll = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(0);
      m.put('forecast', sampleWeather()..['code'] = 95);
      await t.pump();
      expect(rain, findsOneWidget);
      binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await t.pumpAndSettle();
      expect(rain, findsNothing);
      expect(ice, findsNothing);
      expect(binding.hasScheduledFrame, isFalse);
      await close(t);
    },
  );

  testWidgets(
    'portrait tablets show eleven hours before splitting in landscape',
    (t) async {
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': sampleWeather()},
      );
      addTearDown(m.dispose);
      await setupPage(t, m, size: const Size(800, 1024));
      final hourly = find.text('24 小时预报');
      final daily = find.text('未来 7 天预报');
      expect(t.getTopLeft(hourly).dx, closeTo(56 + 18, 1));
      expect(t.getTopLeft(daily).dx, closeTo(t.getTopLeft(hourly).dx, 1));
      expect(t.getTopLeft(daily).dy, greaterThan(t.getBottomLeft(hourly).dy));
      expect(t.getCenter(find.text('4:00')).dx, lessThan(800 - 56));
      t.view.physicalSize = const Size(1280, 800);
      await t.pumpAndSettle();
      expect(t.getTopLeft(hourly).dx, greaterThan(640));
      expect(t.getTopLeft(daily).dx, lessThan(640));
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets(
    'the hourly strip uses 24 columns including the observation and aligns the lows',
    (t) async {
      final data = sampleWeather();
      data['hours'][1]['temp'] = -8.9;
      data['days'][0]['low'] = -1.2;
      data['days'][1]['low'] = -12.2;
      final m = AppModel(
        clock: () => date,
        persistent: false,
        preferences: {'forecast': data},
      );
      addTearDown(m.dispose);
      await setupPage(t, m);
      expect(find.text('现在'), findsOneWidget);
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('00:00'), findsNothing);
      expect(find.text('17:00'), findsOneWidget);
      expect(find.text('18:00'), findsNothing);
      expect(find.text('-8°'), findsOneWidget);
      final low = find.text('-12°');
      final first = find.text('-1°');
      expect(t.getTopRight(low).dx, closeTo(t.getTopRight(first).dx, .5));
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets(
    'before dawn the sunset tile separates sunrise from the countdown',
    (t) async {
      final m = AppModel(
        clock: () => DateTime.utc(2026, 12, 21, 21, 25),
        persistent: false,
        preferences: {'forecast': sampleWeather()},
      );
      addTearDown(m.dispose);
      await setupPage(t, m);
      await reveal(t, '日落');
      final time = find.text('1小时47分钟后');
      final caption = find.text('日出');
      expect(
        t.getTopLeft(caption).dy,
        greaterThanOrEqualTo(t.getBottomLeft(time).dy),
      );
      expect(t.getTopLeft(caption).dx, closeTo(t.getTopLeft(time).dx, 1));
      expect(find.text('日出 07:12', findRichText: true), findsOneWidget);
      await tap(t, '日落');
      expect(time, findsNWidgets(2));
      expect(find.text('日出 07:12 日落 17:24'), findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets('sunlight can continue past midnight in the forecast city', (
    t,
  ) async {
    final data = sampleWeather();
    data['days'][0]['sunrise'] = '21:45';
    data['days'][0]['sunset'] = '02:36';
    final m = AppModel(
      clock: () => DateTime.utc(2026, 12, 21, 15, 30),
      persistent: false,
      preferences: {'forecast': data},
    );
    addTearDown(m.dispose);
    await setupPage(t, m);
    await reveal(t, '日落');
    expect(find.text('3小时6分钟后'), findsOneWidget);
    await tap(t, '日落');
    expect(find.text('3小时6分钟后'), findsNWidgets(2));
    expect(find.text('21:45 → 02:36'), findsOneWidget);
    await close(t);
  });

  for (final (size, scale, lang) in [
    (const Size(320, 568), 2.0, 4),
    (const Size(280, 600), 1.3, 0),
    (const Size(610, 320), 1.5, 3),
    (const Size(840, 1194), 1.0, 1),
    (const Size(1280, 860), 1.2, 2),
  ]) {
    testWidgets('weather adapts to $size at $scale in language $lang', (
      t,
    ) async {
      final f = advisoryWeather()
        ..['night'] = false
        ..['nowcast']['time'] = '2026-12-21T15:15'
        ..['temp'] = '-32'
        ..['city'] = 'Saint-Remy-en-Bouzemont-Saint-Genest-et-Isson'
        ..['rain'] = .32
        ..['code'] = 63;
      f['air']['aqi'] = 141;
      final m = AppModel(
        clock: () => DateTime.utc(2026, 12, 21, 7, 15),
        persistent: false,
        preferences: {'language': lang, 'forecast': f},
      );
      await setupPage(t, m, size: size, scale: scale);
      String tr(String s) => Strings.translate(lang, s);
      await reveal(t, tr('查看更多信息'));
      await tap(t, tr('查看更多信息'));
      expect(find.text(tr('每日详情')), findsOneWidget);
      await t.tap(find.byTooltip(tr('关闭')));
      await t.pumpAndSettle();
      for (final metric in ['气压', '日落']) {
        await reveal(t, tr(metric));
        await tap(t, tr(metric));
        expect(find.byTooltip(tr('关闭')), findsOneWidget);
        await t.tap(find.byTooltip(tr('关闭')));
        await t.pumpAndSettle();
      }
      await reveal(t, tr('清除城市和天气数据'));
      expect(t.takeException(), isNull);
      await close(t);
    });
  }
}
