import '../../domain/values.dart';

/// Chinese service codes are not WMO codes. Preserve the precise local
/// condition for text and map to a WMO family for the shared sky and icons.
const _conditions = <int, (String, int)>{
  0: ('晴', 0),
  1: ('多云', 2),
  2: ('阴', 3),
  3: ('阵雨', 80),
  4: ('雷阵雨', 95),
  5: ('冰雹', 96),
  6: ('雨夹雪', 77),
  7: ('小雨', 61),
  8: ('中雨', 63),
  9: ('大雨', 65),
  10: ('暴雨', 82),
  11: ('大暴雨', 82),
  12: ('特大暴雨', 82),
  13: ('阵雪', 85),
  14: ('小雪', 71),
  15: ('中雪', 73),
  16: ('大雪', 75),
  17: ('暴雪', 86),
  18: ('雾', 45),
  19: ('冻雨', 67),
  20: ('沙尘暴', 48),
  21: ('小到中雨', 63),
  22: ('中到大雨', 65),
  23: ('大到暴雨', 82),
  24: ('暴雨到大暴雨', 82),
  25: ('大暴雨到特大暴雨', 82),
  26: ('小到中雪', 73),
  27: ('中到大雪', 75),
  28: ('大到暴雪', 86),
  29: ('浮尘', 48),
  30: ('扬沙', 48),
  31: ('强沙尘暴', 48),
  32: ('浓雾', 45),
  33: ('大风', 3),
  34: ('小雪', 71),
  35: ('雾', 45),
  49: ('强浓雾', 45),
  53: ('霾', 48),
  54: ('中度霾', 48),
  55: ('重度霾', 48),
  56: ('严重霾', 48),
  57: ('大雾', 45),
  58: ('特强浓雾', 45),
  301: ('雨', 61),
  302: ('雪', 71),
};

Json chinaCondition(Object? code, [String description = '']) {
  final key = int.tryParse('$code'.replaceFirst(RegExp(r'^[dn]'), ''));
  final pair =
      _conditions[key] ??
      _conditions.values.where((e) => e.$1 == description).firstOrNull;
  return {
    if (pair != null) 'code': pair.$2,
    if (description.isNotEmpty || pair != null)
      'condition': description.isEmpty ? pair!.$1 : description,
  };
}

double? reading(Object? raw, {double min = 0, double max = 1000000}) {
  final n = raw is num ? raw.toDouble() : double.tryParse('$raw');
  return n != null && n >= min && n <= max ? n : null;
}

double? degrees(Object? raw) => reading(raw, min: -150, max: 150);
double? percent(Object? raw) => reading(raw, max: 100);

/// China Weather publishes JSON objects in a script, not a JSON document.
/// Extract only the requested assignment and never execute response text.
abstract final class ChinaWeather {
  static Json assignment(String script, String name) {
    final start = RegExp(
      r'\bvar\s+' + RegExp.escape(name) + r'\s*=\s*(?=\{)',
    ).firstMatch(script)?.end;
    if (start == null) return {};
    var depth = 0;
    var quoted = false;
    for (int i = start; i < script.length; i++) {
      final ch = script.codeUnitAt(i);
      if (quoted && ch == 92) {
        i++;
      } else if (ch == 34) {
        quoted = !quoted;
      } else if (!quoted && ch == 123) {
        depth++;
      } else if (!quoted && ch == 125 && --depth == 0) {
        try {
          return object(decodeJson(script.substring(start, i + 1)));
        } on FormatException {
          return {};
        }
      }
    }
    return {};
  }

  static List<Json> _indices(String index) {
    final data = object(assignment(index, 'dataZS')['zs']);
    return [
      for (final key in data.keys.where((k) => k.endsWith('_name')))
        if (data.str(key).trim().isNotEmpty)
          {
            'name': data.str(key).trim(),
            'level': data
                .str('${key.substring(0, key.length - 5)}_hint')
                .trim(),
            'tip': data.str('${key.substring(0, key.length - 5)}_des_s').trim(),
          },
    ];
  }

  static List<Json> _alerts(String index) => [
    for (final entry in objects(assignment(index, 'alarmDZ')['w']))
      {
        'title': "${entry.str('w1')}${entry.str('w2')}",
        'type': entry.str('w5'),
        'level': entry.str('w7'),
        'detail': entry.str('w9'),
        'pubTime': entry.str('w8'),
      },
  ];

  static Json read(String index, {Json? conditions, required DateTime now}) {
    final sk = conditions ?? assignment(index, 'dataSK');
    final today = object(assignment(index, 'cityDZ')['weatherinfo']);
    final local = now.toUtc().add(const Duration(hours: 8));
    final time = parseHm(sk.str('time'));
    final date = time != null && time > local.hour * 60 + local.minute + 60
        ? local.subtract(const Duration(days: 1))
        : local;
    final high = degrees(today['temp']), low = degrees(today['tempn']);
    final day = chinaCondition(today['weathercode'], today.str('weather'));
    final aqi = reading(sk['aqi'], max: 1000);
    final direction = const [
      '北风',
      '东北风',
      '东风',
      '东南风',
      '南风',
      '西南风',
      '西风',
      '西北风',
    ].indexOf(sk.str('WD'));
    return {
      'utcOffset': 28800,
      if (sk.str('cityname').isNotEmpty) 'district': sk.str('cityname'),
      'temp': ?degrees(sk['temp']),
      ...chinaCondition(sk['weathercode'], sk.str('weather')),
      'humidity': ?percent(sk.str('SD').replaceAll('%', '')),
      'pressure': ?reading(sk['qy']),
      'wind': ?reading(sk.str('wse').replaceAll('km/h', '')),
      if (direction >= 0) 'angle': direction * 45,
      'rain': ?reading(sk['rain']),
      'visibility': ?reading(sk.str('njd').replaceAll('km', '')),
      if (time != null) 'time': '${date.iso} ${hm(time)}',
      if (aqi != null)
        'air': {'standard': 'cn', 'aqi': aqi, 'pm25': ?reading(sk['aqi_pm25'])},
      'days': [
        if (high != null && low != null && high >= low && day['code'] != null)
          {
            'date': local.iso,
            'high': high,
            'low': low,
            ...day,
            if (today.str('weathern').isNotEmpty)
              'nightCondition': today.str('weathern'),
          },
      ],
      'indices': _indices(index),
      'alerts': _alerts(index),
    };
  }
}
