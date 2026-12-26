import '../../domain/values.dart';
import 'alerts.dart';
import 'source.dart';

typedef WeatherPart = ({WeatherSource source, Json data});

/// Merge normalized reports by provider priority. Only temperature and
/// apparent temperature vote. For other fields the next source fills holes.
abstract final class WeatherFusion {
  static double? _median(List<WeatherPart> parts, String field) {
    final samples = <(double, int)>[];
    var total = 0;
    for (final part in parts) {
      final value = double.tryParse('${part.data[field]}');
      if (value == null || !value.isFinite) continue;
      final weight = part.source.weight;
      total += weight;
      samples.add((value, weight));
    }
    samples.sort((a, b) => a.$1.compareTo(b.$1));
    var weight = 0;
    for (final sample in samples) {
      weight += sample.$2;
      if (weight * 2 >= total) return sample.$1;
    }
    return null;
  }

  static void _fill(Json result, Json row, {bool skipRain = false}) {
    final hasCondition = result['code'] != null;
    for (final e in row.entries) {
      if (hasCondition && e.key == 'condition') continue;
      if (skipRain && (e.key == 'probability' || e.key == 'rain')) continue;
      if (e.value != null && e.value != '') result[e.key] ??= e.value;
    }
  }

  static List<Json> _timeline(List<WeatherPart> parts, {required bool hourly}) {
    final field = hourly ? 'hours' : 'days';
    final lines = [for (final part in parts) objects(part.data[field])];
    lines.removeWhere((line) => line.isEmpty);
    if (lines.isEmpty) return [];
    if (!hourly) {
      final longest = lines.reduce((a, b) => a.length >= b.length ? a : b);
      lines.remove(longest);
      lines.insert(0, longest);
    }
    final noRain =
        hourly &&
        !lines.first.any(
          (row) => row['probability'] != null || row['rain'] != null,
        );
    final slots = <String, Json>{};
    for (final line in lines) {
      for (final row in line) {
        final time = row.str(hourly ? 'time' : 'date');
        if (time.isEmpty) continue;
        final stamp = hourly ? time.split(':').first : time;
        final previous = slots[stamp];
        if (previous == null) {
          slots[stamp] = row;
        } else {
          _fill(previous, row, skipRain: noRain);
        }
      }
    }
    final keys = slots.keys.toList()..sort();
    return [
      for (final key in keys)
        if (slots[key] case final row?
            when row['code'] != null &&
                (hourly
                    ? row['temp'] != null
                    : row['high'] != null &&
                          row['low'] != null &&
                          row.real('low') <= row.real('high')))
          row,
    ];
  }

  static Json air(Json local, Json global) {
    if (local['aqi'] == null) {
      return {
        for (final key in ['pm25', 'pm10', 'o3', 'no2', 'so2', 'co'])
          key: ?local[key],
        ...global,
      };
    }
    return {
      for (final key in ['pm25', 'pm10', 'o3', 'no2', 'so2', 'co'])
        key: ?global[key],
      ...local,
    };
  }

  static Json merge(Iterable<WeatherPart> reports) {
    final parts = reports.where((part) {
      final r = part.data;
      return r['temp'] != null ||
          r['code'] != null ||
          const [
            'hours',
            'days',
            'indices',
            'alerts',
          ].any((key) => r[key] is List && (r[key] as List).isNotEmpty);
    }).toList()..sort((a, b) => b.source.weight.compareTo(a.source.weight));
    final now = <String, dynamic>{};
    final air = <String, dynamic>{};
    for (final part in parts) {
      final data = part.data;
      _fill(now, data);
      _fill(air, object(data['air']));
    }
    final temperature = _median(parts, 'temp');
    if (temperature == null || now['code'] == null) {
      throw const FormatException('天气数据暂不可用');
    }
    final hours = _timeline(parts, hourly: true);
    final days = _timeline(parts, hourly: false);
    if (now['dew'] == null && hours.isNotEmpty && hours.first['dew'] != null) {
      now['dew'] = hours.first['dew'];
    }
    return {
      ...now,
      'temp': temperature.round().toString(),
      'feel': ?_median(parts, 'feel'),
      'hours': hours,
      'days': days,
      if (air.isNotEmpty) 'air': air,
      'indices': parts
          .map((p) => objects(p.data['indices']))
          .firstWhere((v) => v.isNotEmpty, orElse: () => []),
      'alerts': WeatherAlerts.merge(
        parts.expand((p) => objects(p.data['alerts'])),
      ),
      'sources': [for (final part in parts) part.source.key],
    };
  }
}
