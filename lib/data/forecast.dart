import 'package:timezone/timezone.dart' as tz;
import '../domain/values.dart';
import 'time_zones.dart';

/// Normalize Open-Meteo's column-oriented responses into small, bounded
/// snapshots. Missing samples stay missing: zero rainfall and no data are
/// distinct states. Timestamps are local to the selected place.
abstract final class Forecast {
  static const readings = {
    'temp': 'temperature_2m',
    'feel': 'apparent_temperature',
    'code': 'weather_code',
    'humidity': 'relative_humidity_2m',
    'wind': 'wind_speed_10m',
    'angle': 'wind_direction_10m',
    'pressure': 'pressure_msl',
    'dew': 'dew_point_2m',
    'visibility': 'visibility',
    'uv': 'uv_index',
    'rain': 'precipitation',
    'cloud': 'cloud_cover',
    'day': 'is_day',
  };
  static const hourly = {
    ...readings,
    'probability': 'precipitation_probability',
  };
  static const daily = {
    'code': 'weather_code',
    'low': 'temperature_2m_min',
    'high': 'temperature_2m_max',
    'feelLow': 'apparent_temperature_min',
    'feelHigh': 'apparent_temperature_max',
    'uv': 'uv_index_max',
    'rain': 'precipitation_sum',
    'probability': 'precipitation_probability_max',
    'wind': 'wind_speed_10m_max',
    'angle': 'wind_direction_10m_dominant',
    'humidity': 'relative_humidity_2m_mean',
    'pressure': 'pressure_msl_mean',
    'visibility': 'visibility_mean',
    'dew': 'dew_point_2m_mean',
  };
  static const pollutants = {
    'aqi': 'us_aqi',
    'pm25': 'pm2_5',
    'pm10': 'pm10',
    'o3': 'ozone',
    'no2': 'nitrogen_dioxide',
    'so2': 'sulphur_dioxide',
    'co': 'carbon_monoxide',
    // Use the provider's time-weighted sub-indices for each cell's tint.
    'pm25Aqi': 'us_aqi_pm2_5',
    'pm10Aqi': 'us_aqi_pm10',
    'o3Aqi': 'us_aqi_ozone',
    'no2Aqi': 'us_aqi_nitrogen_dioxide',
    'so2Aqi': 'us_aqi_sulphur_dioxide',
    'coAqi': 'us_aqi_carbon_monoxide',
  };

  static Json values(Json data, Map<String, String> fields) {
    final result = <String, dynamic>{};
    for (final entry in fields.entries) {
      final n = data[entry.value];
      if (n is! num || !n.isFinite) continue;
      final key = entry.key;
      final valid = switch (key) {
        'temp' ||
        'feel' ||
        'dew' ||
        'high' ||
        'low' ||
        'feelLow' ||
        'feelHigh' => n.abs() <= 150,
        'code' => n >= 0 && n <= 99 && n == n.truncate(),
        'day' => n == 0 || n == 1,
        'angle' => n >= 0 && n <= 360,
        'probability' || 'humidity' || 'cloud' => n >= 0 && n <= 100,
        _ => n >= 0 && n <= 1000000,
      };
      if (valid) result[key] = key == 'visibility' ? n / 1000 : n;
    }
    return result;
  }

  static Iterable<Json> _rows(Json data, int count) sync* {
    final times = data['time'];
    if (times is! List) return;
    for (var i = 0; i < times.length && i < count; i++) {
      yield {
        for (final e in data.entries)
          if (e.value case final List column when i < column.length)
            e.key: column[i],
      };
    }
  }

  static final _timestamp = RegExp(
    r'^\d{4}-\d\d-\d\dT([01]\d|2[0-3]):[0-5]\d$',
  );
  static String? _time(String s) {
    if (!_timestamp.hasMatch(s) || parseDate(s.substring(0, 10)) == null) {
      return null;
    }
    return s;
  }

  static List<Json> days(Json data) {
    if (data['days'] is List) return objects(data['days']).take(7).toList();
    final result = <Json>[];
    for (final row in _rows(object(data['daily']), 7)) {
      final date = parseDate(row['time']);
      final nums = values(row, daily);
      if (date == null ||
          nums['code'] == null ||
          nums['low'] == null ||
          nums['high'] == null ||
          nums.real('low') > nums.real('high')) {
        continue;
      }
      result.add({
        'date': date.iso,
        ...nums,
        for (final key in ['sunrise', 'sunset'])
          if (_time(row.str(key)) case final String s) key: s.substring(11),
      });
    }
    return result;
  }

  static List<Json> hours(Json data) {
    final result = <Json>[];
    for (final row in _rows(object(data['hourly']), 24)) {
      final time = _time(row.str('time'));
      final nums = values(row, hourly);
      if (time == null || nums['temp'] == null || nums['code'] == null) {
        continue;
      }
      result.add({'time': time, ...nums});
    }
    return result;
  }

  static Json air(Json data) {
    final samples = <Json>[];
    for (final row in _rows(object(data['hourly']), 24)) {
      final time = _time(row.str('time'));
      final aqi = values(row, const {'aqi': 'us_aqi'})['aqi'];
      if (time != null && aqi != null) samples.add({'time': time, 'aqi': aqi});
    }
    return {
      ...values(object(data['current']), pollutants),
      if (samples.isNotEmpty) 'hours': samples,
    };
  }

  static List<Json> precipitation(Json data) {
    final result = <Json>[];
    // Accumulation is for the preceding interval. The first timestamp
    // covers the past quarter-hour, followed by eight future samples.
    for (final row in _rows(object(data['minutely_15']), 9).skip(1)) {
      final time = _time(row.str('time'));
      if (time == null) continue;
      result.add({
        'time': time,
        ...values(row, const {'rain': 'precipitation'}),
      });
    }
    return result;
  }

  static Json read(Json data) {
    final c = object(data['current']);
    final nums = values(c, readings);
    if (nums['temp'] == null || nums['code'] == null) {
      throw const FormatException('天气数据暂不可用');
    }
    final offset = data.integer('utc_offset_seconds');
    return {
      ...nums,
      'temp': nums.real('temp').round().toString(),
      'night': nums.integer('day', 1) == 0,
      'time': _time(c.str('time'))?.replaceFirst('T', ' ') ?? '',
      if (data['utc_offset_seconds'] is num && offset.abs() <= 14 * 3600)
        'utcOffset': offset,
      if (data.str('timezone').isNotEmpty && data.str('timezone').length <= 128)
        'timezone': data.str('timezone'),
      'days': days(data),
      'hours': hours(data),
      'rainfall': precipitation(data),
    };
  }
}

/// A clock-relative view of a cached response. Keep the original observation
/// and its timestamp intact, even when the phone is offline for several days.
class ForecastWindow {
  ForecastWindow(this.report, DateTime now) : local = localTime(report, now);
  final Json report;
  final DateTime local;

  static DateTime localTime(Json report, DateTime now) {
    final zone = TimeZones.find(report.str('timezone'));
    if (zone != null) return tz.TZDateTime.from(now, zone);
    final offset = report.integer('utcOffset');
    if (report['utcOffset'] == null || offset.abs() > 14 * 3600) return now;
    return now.toUtc().add(Duration(seconds: offset));
  }

  late final _date = local.iso;
  late final _hour = '${_date}T${digits(local.hour)}:';
  late final _minute = '$_hour${digits(local.minute)}';
  late final days = Forecast.days(
    report,
  ).where((d) => d.str('date').compareTo(_date) >= 0).toList();
  late final today = days.where((d) => d['date'] == _date).firstOrNull;
  late final hours = _hours(report);
  late final rainfall = objects(
    report['rainfall'],
  ).where((r) => r.str('time').compareTo(_minute) > 0).toList();
  late final air = _air();

  /// A rain intensity is relative to its publication minute. Never slide
  /// expired points into the future when reopening an offline forecast.
  late final nowcast = _nowcast();
  List<double?> _nowcast() {
    final cast = object(report['nowcast']);
    final points = cast['values'];
    if (points is! List || points.isEmpty) return [];
    final time = DateTime.tryParse("${cast.str('time')}Z");
    if (time == null) return [];
    final wall = DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
    );
    final skip = wall.difference(time).inMinutes;
    if (skip < -5 || skip >= points.length) return [];
    return [
      for (final v in points.take(120).skip(skip.clamp(0, 120)))
        v is num ? v.toDouble() : null,
    ];
  }

  List<Json> _hours(Json data) => objects(
    data['hours'],
  ).where((h) => h.str('time').compareTo(_hour) >= 0).take(24).toList();
  Json _air() {
    final data = object(report['air']);
    if (data.isNotEmpty) data['hours'] = _hours(data);
    return data;
  }

  bool get showObservation {
    if (hours.isEmpty || !hours.first.str('time').startsWith(_hour)) {
      return false;
    }
    final reading = report.str('time').replaceFirst(' ', 'T');
    return reading.startsWith(_hour) && reading.compareTo(_minute) <= 0;
  }

  bool isNight({bool fallback = false}) {
    final rise = parseHm(today?.str('sunrise'));
    final set = parseHm(today?.str('sunset'));
    if (rise == null || set == null || rise == set) {
      return report.flag('night', fallback);
    }
    final current = local.hour * 60 + local.minute;
    return rise < set
        ? current < rise || current >= set
        : current >= set && current < rise;
  }
}
