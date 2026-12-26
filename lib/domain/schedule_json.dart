import 'values.dart';

/// Explicit persisted fields for the flexible parts of a schedule. Unknown
/// service configuration in older exports does not belong to a timetable.
abstract final class ScheduleJson {
  static Json _fields(
    Json data, {
    List<String> text = const [],
    List<String> flags = const [],
    List<String> integers = const [],
  }) => {
    for (final k in text)
      if (data[k] is String) k: data[k],
    for (final k in flags)
      if (data[k] is bool) k: data[k],
    for (final k in integers)
      if (data[k] is num ||
          data[k] is String && int.tryParse(data.str(k)) != null)
        k: data.integer(k),
  };

  static Json appearance(Json data, {bool local = false}) {
    const sizes = <String, (double, double)>{
      'fontSize': (6, 40),
      'rowHeight': (32, 150),
      'radius': (0, 48),
      'fontScale': (.5, 2),
      'hourHeight': (42, 158),
      'dayHourHeight': (32, 240),
      'wallBlur': (0, 48),
      'brightness': (0, 1.5),
      'opacity': (0, 1),
      'colorStrength': (0, 1),
      'blur': (0, 30),
      'refraction': (0, 18),
      'edgeThickness': (.8, 1.5),
    };
    final image = data.str('wallpaper');
    return {
      ..._fields(
        data,
        flags: const [
          'timeline',
          'dayTimeline',
          'room',
          'teacher',
          'dividers',
          'realDuration',
          'cardGlass',
          'progressiveBlur',
          'rim',
          'gridLines',
          'solidText',
          'hideDarkPhoto',
        ],
      ),
      if (data['wallTheme'] is num)
        'wallTheme': data.integer('wallTheme').clamp(0, 3),
      if (local &&
          RegExp(r'^wallpaper-[a-f0-9-]{1,80}\.img$').hasMatch(image)) ...{
        'wallpaper': image,
        if (data['wallScale'] is num)
          'wallScale': data.real('wallScale').clamp(1.0, 5.0),
        for (final key in ['wallX', 'wallY'])
          if (data[key] is num) key: data.real(key).clamp(-1.0, 1.0),
        if (data['wallLuma'] is num)
          'wallLuma': data.real('wallLuma').clamp(0.0, 1.0),
        if (data['wallAspect'] is num)
          'wallAspect': data.real('wallAspect').clamp(.01, 100.0),
      },
      if (data['align'] is num) 'align': data.integer('align').clamp(0, 3),
      for (final k in ['ink', 'cardInk'])
        if (data[k] is num) k: data.integer(k).toUnsigned(32),
      for (final e in sizes.entries)
        if (data[e.key] is num)
          e.key: data.real(e.key).clamp(e.value.$1, e.value.$2),
    };
  }

  static Json options(Json data) => {
    ..._fields(data, flags: const ['holidays', 'holidayAlt']),
    for (final k in ['before', 'after'])
      if (data[k] != null)
        k: _fields(
          object(unpack(data[k])),
          flags: const ['enabled'],
          integers: const ['startSection', 'endSection'],
        ),
  };

  static Json repeat(Json data) => {
    ..._fields(data, integers: const ['unit', 'interval', 'count', 'ordinal']),
    if (parseDate(data['until']) case final date?) 'until': date.iso,
    for (final k in ['days', 'months', 'monthDays'])
      if (data[k] is List) k: numbers(data[k]).toSet().toList(),
  };

  static Json _sections(Object? data) {
    final map = object(data);
    return {
      for (final p in periodKeys)
        for (int i = 1; i <= 6; i++)
          if (map['${p}_$i'] is String) '${p}_$i': map['${p}_$i'],
    };
  }

  static Json _block(Json block) => {
    ..._fields(
      block,
      text: const ['name', 'startTime', 'endTime'],
      integers: const ['id'],
    ),
    'items': [
      for (final item in records(block['items']))
        _fields(
          item,
          text: const ['name'],
          integers: const ['id', 'startDay', 'endDay'],
        ),
    ],
  };

  static Json routine(Json data, {bool base = true}) {
    final overrides = object(data['weekdayTimes']);
    return {
      ..._fields(
        data,
        text: const ['name'],
        flags: const [
          'quickTimeEnabled',
          'longBreakEnabled',
          'longBreakMorningEnabled',
          'longBreakAfternoonEnabled',
          'longBreakEveningEnabled',
        ],
        integers: const [
          'id',
          'effectiveMonth',
          'effectiveDay',
          'classDuration',
          'shortBreak',
          'longBreakMorning',
          'longBreakAfternoon',
          'longBreakEvening',
          'longBreakMorningSection',
          'longBreakAfternoonSection',
          'longBreakEveningSection',
          'morningStartHour',
          'morningStartMinute',
          'afternoonStartHour',
          'afternoonStartMinute',
          'eveningStartHour',
          'eveningStartMinute',
          'morningSections',
          'afternoonSections',
          'eveningSections',
        ],
      ),
      if (data['sectionNames'] != null)
        'sectionNames': _sections(data['sectionNames']),
      if (data['sectionTimes'] != null)
        'sectionTimes': _sections(data['sectionTimes']),
      if (data['weekdayTimes'] != null)
        'weekdayTimes': {
          for (int d = 1; d <= 7; d++)
            if (overrides['$d'] != null) '$d': _sections(overrides['$d']),
        },
      if (data['specialBlocks'] != null)
        'specialBlocks': records(data['specialBlocks']).map(_block).toList(),
      if (base && data['routines'] != null)
        'routines': [
          for (final season in records(data['routines']))
            routine(season, base: false),
        ],
    };
  }
}
