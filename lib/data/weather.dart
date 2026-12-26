import '../domain/values.dart';
import 'weather/fusion.dart';
import 'weather/service.dart';
import 'weather/source.dart';

export 'weather/service.dart' show WeatherPlace, CityMatch, WeatherService;
export 'weather/source.dart' show WeatherSource;

enum WeatherIssue { location, denied, network }

/// The chosen city is private to this installation. A late reply can never
/// restore a cleared city or supersede a more recent selection.
class WeatherFeed {
  WeatherFeed(
    this.service,
    this.prefs,
    this.clock,
    this.notify, {
    this.statusChanged,
  });
  final void Function()? statusChanged;
  WeatherIssue? issue;
  void report(WeatherIssue next) {
    if (issue == next) return;
    issue = next;
    statusChanged?.call();
  }

  final WeatherService service;
  final Json prefs;
  final DateTime Function() clock;
  final void Function() notify;
  int _revision = 0;
  bool _refreshing = false;
  int? _lastAutomaticAttempt;
  static const _interval = Duration(minutes: 15);
  Json get _cache => object(prefs['forecast']);
  Json get current {
    final cache = _cache;
    final fetched = cache['fetched'];
    if (fetched is int &&
        clock().millisecondsSinceEpoch - fetched >
            Duration.millisecondsPerDay) {
      return {};
    }
    return cache;
  }

  WeatherPlace? get place => WeatherPlace.read(_cache);

  // Existing automatic forecasts used only Open-Meteo. Switching them to a
  // different recipient requires a deliberate selection in Preferences.
  WeatherSource get source =>
      !prefs.containsKey('weatherSource') && !prefs.containsKey('forecast')
      ? WeatherSource.fusion
      : WeatherSource.read(prefs['weatherSource']);
  WeatherSource get currentSource => WeatherSource.read(_cache['model']);

  void choose(WeatherSource value) {
    if (value == source) return;
    _invalidate();
    prefs['weatherSource'] = value.key;
    notify();
  }

  void _invalidate() {
    service.cancel();
    issue = null;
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
    if (_refreshing) service.cancel();
    final chosen = source;
    final revision = ++_revision;
    _refreshing = true;
    bool valid() => revision == _revision && (!automatic || enabled);
    try {
      final extra = withAir && chosen.usesOpenMeteo
          ? service.air(city).onError<Exception>((_, _) => <String, dynamic>{})
          : null;
      final result = await service.fetch(city, source: chosen);
      if (!valid()) return;
      issue = null;
      prefs['weatherSource'] = chosen.key;
      prefs['forecast'] = {
        ...result,
        'model': chosen.key,
        if (withAir) 'includeAir': true,
        'fetched': clock().millisecondsSinceEpoch,
      };
      notify();
      if (extra != null) {
        final air = await extra;
        if (valid() &&
            (air['aqi'] != null ||
                air['pm25'] != null ||
                air['pm10'] != null)) {
          prefs['forecast'] = {
            ...current,
            'air': WeatherFusion.air(object(result['air']), air),
          };
          notify();
        }
      }
    } on Exception {
      if (!valid()) return;
      report(WeatherIssue.network);
      rethrow;
    } finally {
      if (revision == _revision) _refreshing = false;
    }
  }

  void setEnabled(bool enabled) {
    if (!enabled) _invalidate();
    prefs['weather'] = enabled;
    notify();
  }

  void setAutomatic(bool enabled) {
    if (!enabled) _invalidate();
    prefs['refreshWeather'] = enabled;
    notify();
  }

  bool get enabled =>
      prefs.flag('weather', true) && prefs.flag('refreshWeather');
  Future<void> onToday() async {
    if (!enabled || _refreshing) return;
    final city = place;
    if (city == null) return;
    final now = clock().millisecondsSinceEpoch;
    bool recent(int? time, Duration interval) =>
        time != null && now >= time && now - time < interval.inMilliseconds;
    if (recent(_lastAutomaticAttempt, const Duration(minutes: 1)) ||
        (currentSource == source &&
            recent(current.integer('fetched'), _interval))) {
      return;
    }
    _lastAutomaticAttempt = now;
    try {
      await refresh(
        city,
        automatic: true,
        withAir: _cache.flag('includeAir') || _cache['air'] != null,
      );
    } on Exception {
      // Keep the last successful forecast. Manual refresh exposes failures.
    }
  }

  void dispose() => _invalidate();
}
