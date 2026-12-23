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
  @override
  Future<Json> fetch(
    WeatherPlace place, {
    WeatherSource source = WeatherSource.automatic,
  }) async {
    calls.add(place);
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
  }) async {
    setup(t, size);
    final platform = t.binding.platformDispatcher;
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    await show(t, model, const WeatherPage(), scale: scale);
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
      clock = DateTime.utc(2026, 12, 21, 9, 24);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(photo('cloudy_night'), findsWidgets);
      expect(photo('cloudy'), findsNothing);
      await close(t);
    },
  );

  final date = DateTime.utc(2026, 12, 21, 11, 15);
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
      await t.tap(find.byKey(const ValueKey('weather-plot-aqi')));
      await t.pumpAndSettle();
      expect(find.text('19:00 36'), findsNothing);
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
        await dismiss();
        expect(t.takeException(), isNull);
      }
      expect(m.weather.place?.name, '北京');
      await close(t);
    },
  );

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
      final f = sampleWeather(night: false)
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
      await reveal(t, tr('清除城市和天气数据'));
      expect(t.takeException(), isNull);
      await close(t);
    });
  }
}
