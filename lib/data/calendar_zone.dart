part of 'calendar.dart';

/// A private TZID belongs to a single VCALENDAR. Prefer the system/IANA
/// database and resolve embedded offsets only for names absent from it.
class _VTimeZone {
  static String id(String raw) =>
      raw.trim().replaceAll('"', '').replaceFirst(RegExp('^/'), '');
  String name = '';
  final _parts = <Map<String, String>>[];
  Map<String, String>? _active;
  void add(String key, String value) {
    if (key == 'TZID') {
      name = id(value);
    } else if (key == 'BEGIN' &&
        const {'DAYLIGHT', 'STANDARD'}.contains(value.toUpperCase())) {
      final part = <String, String>{};
      _parts.add(part);
      _active = part;
    } else if (key == 'END') {
      _active = null;
    } else {
      _active?[key] = value.trim().toUpperCase();
    }
  }

  late final _changes = _parts.map(_ZoneChange.new).toList();
  final _years = <int, List<(DateTime, Duration)>>{};

  Duration offsetAt(DateTime wall) {
    if (_changes.isEmpty) throw const FormatException('无法识别日历时区');
    if (_changes.length == 1) return _changes.first.after;
    final changes = _years.putIfAbsent(
      wall.year,
      () => [
        for (final rule in _changes)
          for (final instant in rule.near(wall.year)) (instant, rule.after),
      ]..sort((a, b) => a.$1.compareTo(b.$1)),
    );
    for (final (time, offset) in changes.reversed) {
      if (!time.isAfter(wall)) return offset;
    }
    return _changes.first.before;
  }
}

class _ZoneChange {
  _ZoneChange(Map<String, String> data)
    : start = _CalendarTime.parse(data['DTSTART'] ?? '').wall,
      before = _offset(data['TZOFFSETFROM'] ?? data['TZOFFSETTO']),
      after = _offset(data['TZOFFSETTO']),
      rule = _ruleFields(data['RRULE'] ?? '');
  final DateTime start;
  final Duration before, after;
  final Map<String, String> rule;

  static final _signed = RegExp(r'^([+-])(\d{2}):?(\d{2})(?::?(\d{2}))?$');
  static Duration _offset(String? raw) {
    final match = _signed.firstMatch(raw ?? '');
    if (match == null) throw const FormatException('无法识别日历时区');
    final h = int.parse(match[2]!),
        m = int.parse(match[3]!),
        s = int.parse(match[4] ?? '0');
    if (h > 23 || m > 59 || s > 59) throw const FormatException('无法识别日历时区');
    final duration = Duration(hours: h, minutes: m, seconds: s);
    return match[1] == '-' ? -duration : duration;
  }

  static const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  static final _byDay = RegExp(r'^([+-]?[1-5])([A-Z]{2})$');
  Iterable<DateTime> near(int year) sync* {
    yield start;
    if (rule['FREQ'] != 'YEARLY') return;
    final month = int.tryParse(rule['BYMONTH'] ?? '') ?? start.month;
    final byDay = rule['BYDAY'];
    final until = rule['UNTIL'];
    final last = until == null
        ? year
        : _CalendarTime.parse(until).wall.year.clamp(1, year);
    for (var y = last - 1; y <= last; y++) {
      if (y <= start.year) continue;
      int day = int.tryParse(rule['BYMONTHDAY'] ?? '') ?? start.day;
      if (byDay != null) {
        final m = _byDay.firstMatch(byDay);
        if (m == null || !_days.contains(m[2])) {
          throw const FormatException('无法识别日历时区');
        }
        final nth = int.parse(m[1]!);
        final weekday = _days.indexOf(m[2]!) + 1;
        final anchor = nth > 0
            ? DateTime.utc(y, month)
            : DateTime.utc(y, month + 1, 0);
        day = nth > 0
            ? 1 + (weekday - anchor.weekday) % 7 + 7 * (nth - 1)
            : anchor.day - (anchor.weekday - weekday) % 7 + 7 * (nth + 1);
      }
      final time = DateTime.utc(
        y,
        month,
        day,
        start.hour,
        start.minute,
        start.second,
      );
      if (time.month == month) yield time;
    }
  }
}
