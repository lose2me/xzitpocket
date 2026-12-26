import '../../domain/values.dart';
import 'china.dart';

/// All Xiaomi clock values refer to China Standard Time. Represent the
/// local wall clock using UTC arithmetic so phone time zones never leak in.
abstract final class XiaomiWeather {
  static DateTime? _local(Object? value) {
    if (value is! String || value.length < 16) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    return parsed.isUtc
        ? parsed.add(const Duration(hours: 8))
        : DateTime.utc(
            parsed.year,
            parsed.month,
            parsed.day,
            parsed.hour,
            parsed.minute,
          );
  }

  static String _stamp(DateTime time) =>
      time.toIso8601String().substring(0, 16);
  static Object? _value(Json map, String key) => object(map[key])['value'];
  static List _list(Json map, String key) => switch (_value(map, key)) {
    final List values => values,
    _ => const [],
  };

  static List<Json> _hours(Json h) {
    final start = _local(object(h['temperature'])['pubTime']);
    if (start == null) return [];
    final temps = _list(h, 'temperature');
    final codes = _list(h, 'weather');
    final winds = _list(h, 'wind');
    final aqis = _list(h, 'aqi');
    return [
      for (int i = 0; i < temps.length && i < 48; i++)
        {
          'time': _stamp(start.add(Duration(hours: i))),
          'temp': ?degrees(temps[i]),
          ...chinaCondition(codes.elementAtOrNull(i)),
          'wind': ?reading(object(winds.elementAtOrNull(i))['speed']),
          'angle': ?reading(
            object(winds.elementAtOrNull(i))['direction'],
            max: 360,
          ),
          'aqi': ?reading(aqis.elementAtOrNull(i), max: 1000),
        },
    ];
  }

  static List<Json> _days(Json daily, DateTime? observed) {
    final temps = _list(daily, 'temperature');
    final codes = _list(daily, 'weather');
    final suns = _list(daily, 'sunRiseSet');
    final winds = object(daily['wind']);
    final directions = _list(winds, 'direction');
    final speeds = _list(winds, 'speed');
    final probability = _list(daily, 'precipitationProbability');
    final aqis = _list(daily, 'aqi');
    final base = _local(object(suns.firstOrNull)['from']) ?? observed;
    if (base == null) return [];
    final rows = <Json>[];
    for (int i = 0; i < temps.length && i < 7; i++) {
      final t = object(temps[i]), code = object(codes.elementAtOrNull(i));
      final sun = object(suns.elementAtOrNull(i));
      final rise = _local(sun['from']), set = _local(sun['to']);
      final night = chinaCondition(code['to']);
      rows.add({
        'date': (rise ?? base.add(Duration(days: i))).iso,
        'high': ?degrees(t['from']),
        'low': ?degrees(t['to']),
        ...chinaCondition(code['from']),
        'nightCondition': ?night['condition'],
        if (rise != null) 'sunrise': _stamp(rise).substring(11),
        if (set != null) 'sunset': _stamp(set).substring(11),
        'probability': ?percent(probability.elementAtOrNull(i)),
        'wind': ?reading(object(speeds.elementAtOrNull(i))['from']),
        'angle': ?reading(
          object(directions.elementAtOrNull(i))['from'],
          max: 360,
        ),
        'aqi': ?reading(aqis.elementAtOrNull(i), max: 1000),
      });
    }
    return rows;
  }

  static Json _air(Json aqi, List<Json> hours) {
    final co = reading(aqi['co']);
    return {
      'standard': 'cn',
      'aqi': ?reading(aqi['aqi'], max: 1000),
      if (aqi.str('primary').isNotEmpty) 'primary': aqi.str('primary'),
      for (final key in ['pm25', 'pm10', 'o3', 'no2', 'so2'])
        key: ?reading(aqi[key]),
      // The shared snapshot stores all concentrations in micrograms per m³.
      if (co != null) 'co': co * 1000,
      'hours': [
        for (final row in hours)
          if (row['aqi'] != null) {'time': row['time'], 'aqi': row['aqi']},
      ],
    };
  }

  static Json read(Json root) {
    final current = object(root['current']);
    final observed = _local(current['pubTime']);
    final wind = object(current['wind']);
    final hours = _hours(object(root['forecastHourly']));
    final air = object(root['aqi']);
    final precipitation = object(object(root['minutely'])['precipitation']);
    final values = precipitation['value'];
    final issued = _local(precipitation['pubTime']);
    return {
      'utcOffset': 28800,
      'temp': ?degrees(_value(current, 'temperature')),
      'feel': ?degrees(_value(current, 'feelsLike')),
      'pressure': ?reading(_value(current, 'pressure')),
      'humidity': ?percent(_value(current, 'humidity')),
      'wind': ?reading(_value(wind, 'speed')),
      'angle': ?reading(_value(wind, 'direction'), max: 360),
      'visibility': ?reading(_value(current, 'visibility')),
      'uv': ?reading(current['uvIndex']),
      ...chinaCondition(current['weather']),
      if (observed != null) 'time': _stamp(observed).replaceFirst('T', ' '),
      'hours': hours,
      'days': _days(object(root['forecastDaily']), observed),
      if (air.isNotEmpty) 'air': _air(air, hours),
      'alerts': [
        for (final entry in objects(root['alerts']))
          {
            for (final key in ['title', 'type', 'level', 'detail', 'pubTime'])
              key: entry.str(key).trim(),
          },
      ],
      if (precipitation.isNotEmpty)
        'nowcast': {
          'headline': precipitation.str('shortDescription'),
          'detail': precipitation.str('description'),
          if (issued != null) 'time': _stamp(issued),
          if (values is List)
            'values': [for (final v in values.take(120)) reading(v)],
        },
    };
  }
}
