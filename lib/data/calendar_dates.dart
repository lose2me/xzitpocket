part of 'calendar.dart';

/// Keep the event's wall clock separate from its instant. In particular BYDAY
/// refers to the source timezone and can be a different weekday on the device.
class _CalendarTime {
  _CalendarTime(this.wall, this.zone, this.allDay, [this.embedded]);
  final _VTimeZone? embedded;
  String? get zoneName => zone?.name ?? embedded?.name;

  // UTC here is a carrier for calendar fields. It allows civil-date arithmetic
  // without the device's own daylight-saving transitions normalizing the input.
  final DateTime wall;
  final tz.Location? zone;
  final bool allDay;
  late final local = on(wall);

  static final _stamp = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$',
    caseSensitive: false,
  );

  // Outlook/Exchange zone names and prefixed tzfiles in Android exports.
  static const _windows = {
    'China Standard Time': 'Asia/Shanghai',
    'Taipei Standard Time': 'Asia/Taipei',
    'Tokyo Standard Time': 'Asia/Tokyo',
    'Korea Standard Time': 'Asia/Seoul',
    'Singapore Standard Time': 'Asia/Singapore',
    'India Standard Time': 'Asia/Kolkata',
    'GMT Standard Time': 'Europe/London',
    'W. Europe Standard Time': 'Europe/Berlin',
    'Central Europe Standard Time': 'Europe/Budapest',
    'Romance Standard Time': 'Europe/Paris',
    'Russian Standard Time': 'Europe/Moscow',
    'Eastern Standard Time': 'America/New_York',
    'Central Standard Time': 'America/Chicago',
    'Mountain Standard Time': 'America/Denver',
    'Pacific Standard Time': 'America/Los_Angeles',
    'AUS Eastern Standard Time': 'Australia/Sydney',
  };

  static tz.Location? _zone(String value) {
    final name = value.replaceAll('"', '').trim();
    if (!name.startsWith('/')) return TimeZones.find(_windows[name] ?? name);
    final parts = name.split('/');
    for (final n in [3, 2, 1]) {
      if (parts.length <= n) continue;
      final zone = TimeZones.find(parts.skip(parts.length - n).join('/'));
      if (zone != null) return zone;
    }
    return null;
  }

  factory _CalendarTime.parse(
    String raw, [
    String? zone,
    Map<String, _VTimeZone> zones = const {},
  ]) {
    final m = _stamp.firstMatch(raw.trim());
    if (m == null) throw const FormatException('日历日期格式有误');
    int part(int i) => int.parse(m[i] ?? '0');
    final year = part(1), month = part(2), day = part(3);
    final hour = part(4), minute = part(5), second = part(6);
    final wall = DateTime.utc(year, month, day, hour, minute, second);
    if (year < 1000 ||
        wall.month != month ||
        wall.day != day ||
        hour > 23 ||
        minute > 59 ||
        second > 59) {
      throw const FormatException('无效的日历日期');
    }
    if (m[4] == null) return _CalendarTime(wall, null, true);
    if (m[7] != null) return _CalendarTime(wall, tz.UTC, false);
    if (zone == null) return _CalendarTime(wall, null, false);
    final location = _zone(zone);
    if (location != null) return _CalendarTime(wall, location, false);
    final custom = zones[_VTimeZone.id(zone)];
    if (custom == null) throw const FormatException('无法识别日历时区');
    return _CalendarTime(wall, null, false, custom);
  }

  DateTime on(DateTime day) {
    if (embedded case final custom?) {
      final time = DateTime.utc(
        day.year,
        day.month,
        day.day,
        wall.hour,
        wall.minute,
        wall.second,
      );
      return time.subtract(custom.offsetAt(time)).toLocal();
    }
    final location = zone;
    if (location == null) {
      return DateTime(
        day.year,
        day.month,
        day.day,
        wall.hour,
        wall.minute,
        wall.second,
      );
    }
    final instant = tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day,
      wall.hour,
      wall.minute,
      wall.second,
    );
    return DateTime.fromMillisecondsSinceEpoch(instant.millisecondsSinceEpoch);
  }
}

typedef _DatedValue = ({String value, String? zone});

Map<String, String> _ruleFields(String rule) {
  final fields = <String, String>{};
  for (final field in rule.toUpperCase().split(';')) {
    final i = field.indexOf('=');
    if (i > 0) fields[field.substring(0, i)] = field.substring(i + 1);
  }
  return fields;
}

class _UnsupportedRecurrence extends FormatException {
  const _UnsupportedRecurrence() : super('目前日历课程支持按日或按周重复');
}

class _CalendarSeries {
  _CalendarSeries({required this.legacy, required this.zones});
  final Map<String, _VTimeZone> zones;
  final bool legacy;
  final Json fields = {};
  final extra = <_DatedValue>[];
  final excluded = <_DatedValue>[];
  String? zone, endZone, originalZone;
  _CalendarSeries? master;

  String get uid => fields.str('UID').trim();
  String get recurrence => fields.str('RECURRENCE-ID').trim();
  int get sequence => int.tryParse(fields.str('SEQUENCE')) ?? 0;
  String? get sourceZone =>
      fields.str('DTSTART').toUpperCase().endsWith('Z') ? 'UTC' : zone;

  // An exception can arrive before the master and can contain just a new
  // DTSTART. Inherit the duration, never the absolute end of the first class.
  void inherit(_CalendarSeries parent) {
    master = parent;
    for (final key in const [
      'SUMMARY',
      'DESCRIPTION',
      'X-NEXIO-COURSE',
      'X-NEXIO-COLOR',
    ]) {
      if (fields.str(key).trim().isEmpty && parent.fields.containsKey(key)) {
        fields[key] = parent.fields[key];
      }
    }
    if (fields.str('LOCATION').trim().isEmpty &&
        !fields.containsKey('X-NEXIO-CLASSROOM') &&
        !fields.containsKey('X-NEXIO-TEACHER')) {
      for (final key in const [
        'LOCATION',
        'X-NEXIO-CLASSROOM',
        'X-NEXIO-TEACHER',
      ]) {
        if (parent.fields.containsKey(key)) fields[key] = parent.fields[key];
      }
    }
    parent.excluded.add((
      value: recurrence,
      zone: originalZone ?? parent.sourceZone,
    ));
  }

  _CalendarTime _parse(String raw, String? zone) =>
      _CalendarTime.parse(raw, zone, zones);
  late final start = _parse(fields.str('DTSTART'), zone);
  late final duration = _length();
  late final custom = Span.fromClocks(
    fields.str('X-NEXIO-CUSTOM-START'),
    fields.str('X-NEXIO-CUSTOM-END'),
    overnight: true,
  );

  // RFC 5545 durations are positive for events. Guard before arithmetic so
  // malformed or unbounded values never turn into a short imported lesson.
  static final _clock = RegExp(
    r'^\+?P(?:(\d{1,6})D)?(?:T(?:(\d{1,6})H)?(?:(\d{1,6})M)?(?:(\d{1,6})S)?)?$',
  );
  static Duration _duration(String value) {
    final raw = value.trim().toUpperCase();
    final m = _clock.firstMatch(raw);
    if (m == null || raw.endsWith('T')) {
      throw const FormatException('日历事件的持续时间无效');
    }
    int part(int i) => int.parse(m[i] ?? '0');
    final seconds = ((part(1) * 24 + part(2)) * 60 + part(3)) * 60 + part(4);
    if (seconds <= 0) throw const FormatException('日历事件的持续时间无效');
    if (seconds > Duration.secondsPerDay) {
      throw const FormatException('课程时长不能超过一天');
    }
    return Duration(seconds: seconds);
  }

  Duration _length() {
    if (fields.containsKey('DURATION')) {
      if (fields.containsKey('DTEND')) {
        throw const FormatException('日历事件不能同时指定结束时间和持续时间');
      }
      return _duration(fields.str('DURATION'));
    }
    if (!fields.containsKey('DTEND')) {
      return master?.duration ?? const Duration(hours: 1);
    }
    final end = _parse(fields.str('DTEND'), endZone ?? sourceZone);
    if (start.allDay != end.allDay) {
      throw const FormatException('日历开始和结束时间的格式不一致');
    }
    if (start.allDay) {
      // Android maps a date-only timetable event to the first morning hour.
      return const Duration(hours: 1);
    }
    var last = end.local;
    if (!last.isAfter(start.local) &&
        end.wall.daysFrom(start.wall) == 0 &&
        start.zoneName == end.zoneName) {
      // Older Nexio files repeat the start date for an overnight DTEND.
      last = end.on(end.wall.add(const Duration(days: 1)));
    }
    final elapsed = last.difference(start.local);
    if (elapsed <= Duration.zero) throw const FormatException('日历结束时间必须晚于开始时间');
    if (elapsed > const Duration(days: 1)) {
      throw const FormatException('课程时长不能超过一天');
    }
    return elapsed;
  }

  Span spanFor(DateTime local) {
    final length = duration;
    if (custom != null) return custom!;
    if (start.allDay) return const Span(480, 540);
    final a = local.hour * 60 + local.minute;
    final end = local.add(length);
    final b = end.daysFrom(local) * 1440 + end.hour * 60 + end.minute;
    // Repeated civil times during the autumn clock change cannot be
    // distinguished in a minute grid. Preserve the positive elapsed length.
    final minutes = b <= a ? (length.inSeconds + 59) ~/ 60 : b - a;
    if (minutes > 1440) throw const FormatException('课程时长不能超过一天');
    return Span(a, a + minutes);
  }

  Iterable<DateTime> occurrences(
    int weeks, {
    DateTime? from,
    DateTime? through,
  }) sync* {
    final removed = <int>{};
    final dates = <String>{};
    for (final item in excluded) {
      final exclusion = _parse(item.value, item.zone ?? sourceZone);
      if (exclusion.allDay) {
        dates.add(exclusion.local.iso);
      } else {
        removed.add(exclusion.local.millisecondsSinceEpoch);
      }
    }
    final seen = <int>{};
    bool include(DateTime d) =>
        (from == null || d.daysFrom(from) >= 0) &&
        (through == null || d.daysFrom(through) <= 0) &&
        !dates.contains(d.iso) &&
        !removed.contains(d.millisecondsSinceEpoch) &&
        seen.add(d.millisecondsSinceEpoch);
    for (final time in _regular(weeks, from, through)) {
      if (include(time)) yield time;
    }
    for (final item in extra) {
      final date = _parse(item.value, item.zone ?? sourceZone);
      if (include(date.local)) yield date.local;
    }
  }

  Iterable<DateTime> _regular(
    int weeks,
    DateTime? from,
    DateTime? through,
  ) sync* {
    final rule = recurrence.isEmpty ? fields.str('RRULE') : '';
    if (rule.isEmpty) {
      yield start.local;
      return;
    }
    final parts = _ruleFields(rule);
    final frequency = parts['FREQ'];
    const supported = {'FREQ', 'COUNT', 'UNTIL', 'INTERVAL', 'BYDAY', 'WKST'};
    if (!['DAILY', 'WEEKLY'].contains(frequency) ||
        !supported.containsAll(parts.keys)) {
      throw const _UnsupportedRecurrence();
    }
    const names = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
    final byDay =
        parts['BYDAY']?.split(',').map((n) => names.indexOf(n) + 1).toSet() ??
        <int>{};
    if (byDay.contains(0)) throw const FormatException('重复星期有误');
    final until = parts['UNTIL'] == null
        ? null
        : _parse(parts['UNTIL']!, sourceZone);
    final interval = int.tryParse(parts['INTERVAL'] ?? '1') ?? 0;
    final count = int.tryParse(parts['COUNT'] ?? '2147483647') ?? 0;
    if (count < 1 || count > 0x7fffffff) throw const FormatException('重复次数有误');
    final first = start.wall;
    final pattern = RepeatDays(
      first: first,
      interval: interval,
      weekly: frequency == 'WEEKLY',
      weekdays: byDay,
      weekStart: names.indexOf(parts['WKST'] ?? 'MO') + 1,
    );
    // The local CalDAV window and the source date may be up to two days
    // apart. Filter exact device dates after converting each occurrence.
    final margin = start.zoneName == null ? 0 : 2;
    final offset = from == null
        ? 0
        : (from.daysFrom(first) - margin).clamp(0, 4000000);
    final cap = through != null
        ? through.daysFrom(first) + 1 + margin
        : until == null && parts['COUNT'] == null
        ? weeks * 7
        : 700;
    var iterations = pattern.before(first.add(Duration(days: offset)));
    for (int i = offset; i < cap && iterations < count; i++) {
      final date = first.add(Duration(days: i));
      if (!pattern.matches(date)) continue;
      final actual = start.on(date);
      if (until != null &&
          (until.allDay
              ? date.daysFrom(until.wall) > 0
              : actual.isAfter(until.local))) {
        break;
      }
      iterations++;
      yield actual;
    }
  }
}
