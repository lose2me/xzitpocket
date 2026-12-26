import 'dart:math' as math;
import 'package:xzitpocket/domain/values.dart';

/// Same synthetic conditions and local clock used for the Android reference.
Json sampleWeather({bool night = true}) {
  final date = DateTime.utc(2026, 12, 21, 19);
  String timestamp(int minute) =>
      date.add(Duration(minutes: minute)).toIso8601String().substring(0, 16);
  final now = {
    'city': '北京',
    'latitude': 39.9,
    'longitude': 116.4,
    'time': '2026-12-21 19:15',
    'utcOffset': 28800,
    'temp': '12',
    'night': night,
    'day': night ? 0 : 1,
    'code': 2,
    'feel': 10,
    'humidity': 67,
    'pressure': 1018,
    'angle': 45,
    'wind': 14,
    'visibility': 18.5,
    'cloud': 45,
    'uv': 2,
    'dew': 6,
    'rain': 0,
  };
  return {
    ...now,
    'days': [
      for (var i = 0; i < 7; i++)
        {
          'date': date.add(Duration(days: i)).iso,
          'high': 16 + i % 3,
          'low': 6 + i % 4,
          'feelHigh': 14 + i % 3,
          'feelLow': 5 + i % 4,
          'code': i.isOdd ? 61 : 2,
          'probability': i * 10,
          'sunrise': '07:12',
          'sunset': '17:24',
          'uv': 3,
          'wind': 14,
          'angle': 45,
          'humidity': 67,
          'pressure': 1018,
          'visibility': 18.5,
          'dew': 6,
        },
    ],
    'hours': [
      for (var i = 0; i < 24; i++)
        {
          'time': timestamp(i * 60),
          'temp': 12 + 6 * math.sin(i * .26),
          'code': i % 5 == 2 ? 61 : 2,
          'probability': i % 5 * 20,
          'wind': 8 + i,
          'day': i > 12 && i < 22 ? 1 : 0,
          'humidity': 72 - i,
          'feel': 8 + i * .5,
          'dew': 6,
          'uv': i > 12 ? i % 5 : 0,
          'pressure': 1010 + i,
          'visibility': 10 + i * .3,
        },
    ],
    'rainfall': [
      for (var i = 0; i < 8; i++)
        {'time': timestamp(30 + 15 * i), 'rain': i < 2 || i > 5 ? 0 : i / 7},
    ],
    'air': {
      'aqi': 36,
      'pm25': 12,
      'pm10': 21,
      'so2': 8,
      'no2': 27,
      'co': 900,
      'pm25Aqi': 36,
      'pm10Aqi': 18,
      'so2Aqi': 8,
      'no2Aqi': 12,
      'o3Aqi': 31,
      'coAqi': 10,
      'o3': 71,
      'hours': [
        for (var i = 0; i < 24; i++) {'time': timestamp(i * 60), 'aqi': 36 + i},
      ],
    },
  };
}
