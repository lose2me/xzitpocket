import 'values.dart';

/// Daily and weekly repetitions use local civil dates. Queries may start
/// years after the first meeting, so count earlier occurrences arithmetically.
class RepeatDays {
  RepeatDays({
    required this.first,
    required this.interval,
    required this.weekly,
    required Iterable<int> weekdays,
    this.weekStart = DateTime.monday,
  }) : weekdays = weekdays.where((v) => v >= 1 && v <= 7).toSet() {
    if (interval < 1 ||
        interval > 0x7fffffff ||
        weekStart < 1 ||
        weekStart > 7) {
      throw const FormatException('重复规则有误');
    }
  }

  final DateTime first;
  final int interval, weekStart;
  final bool weekly;
  final Set<int> weekdays;

  int get _startIndex => (first.weekday - weekStart) % 7;

  bool matches(DateTime day) {
    final distance = day.daysFrom(first);
    if (distance < 0) return false;
    if (weekdays.isNotEmpty && !weekdays.contains(day.weekday)) return false;
    if (!weekly) return distance % interval == 0;
    if (weekdays.isEmpty && day.weekday != first.weekday) return false;
    return (distance + _startIndex) ~/ 7 % interval == 0;
  }

  int before(DateTime day) {
    final distance = day.daysFrom(first);
    if (distance <= 0) return 0;
    var total = 0;
    if (weekly) {
      final cycle = interval * 7;
      for (final weekday in weekdays.isEmpty ? {first.weekday} : weekdays) {
        final offset = ((weekday - weekStart) % 7 - _startIndex) % cycle;
        if (offset < distance) total += 1 + (distance - 1 - offset) ~/ cycle;
      }
    } else {
      final entries = 1 + (distance - 1) ~/ interval;
      if (weekdays.isEmpty) return entries;
      // The weekday pattern repeats after at most seven eligible dates.
      for (int i = 0; i < 7 && i < entries; i++) {
        final weekday = 1 + (first.weekday - 1 + i * interval) % 7;
        if (weekdays.contains(weekday)) total += 1 + (entries - i - 1) ~/ 7;
      }
    }
    return total;
  }
}

/// Monthly and yearly rules enumerate only their selected dates. A missing
/// 31st or fifth weekday is skipped and does not consume an occurrence.
class RepeatMonths {
  RepeatMonths(this.first, Json rule)
    : interval = rule.integer('interval', 1).clamp(1, 99),
      annual = rule.integer('unit') == 5,
      ordinal = rule.integer('unit') == 4 ? rule.integer('ordinal', 1) : null,
      weekdays = _values(rule['days'], first.weekday),
      monthDays = _values(rule['monthDays'], first.day),
      months = _values(rule['months'], first.month);

  final DateTime first;
  final bool annual;
  final int interval;
  final int? ordinal;
  final Set<int> weekdays, monthDays, months;

  static Set<int> _values(Object? value, int fallback) {
    final values = numbers(value);
    return values.isEmpty ? {fallback} : values.toSet();
  }

  Set<int> _dates(int year, int month) {
    final end = DateTime(year, month + 1, 0);
    final order = ordinal;
    if (order == null) {
      return {
        for (final d in monthDays)
          if (d == -1) end.day else if (d >= 1 && d <= end.day) d,
      };
    }
    if (order != -1 && (order < 1 || order > 5)) return {};
    final start = DateTime(year, month).weekday;
    final matches = <int>{};
    for (final weekday in weekdays) {
      if (weekday < 1 || weekday > 7) continue;
      final d = order == -1
          ? end.day - (end.weekday - weekday) % 7
          : 1 + (weekday - start) % 7 + (order - 1) * 7;
      if (d <= end.day) matches.add(d);
    }
    return matches;
  }

  Iterable<DateTime> _monthsUntil(DateTime day) sync* {
    if (annual) {
      for (int year = first.year; year <= day.year; year += interval) {
        for (final month in months.toList()..sort()) {
          if (month >= 1 && month <= 12) yield DateTime(year, month);
        }
      }
    } else {
      final elapsed = (day.year - first.year) * 12 + day.month - first.month;
      for (int i = 0; i <= elapsed; i += interval) {
        yield DateTime(first.year, first.month + i);
      }
    }
  }

  /// Ordered dates for a series. An anchor outside the selected dates is
  /// not an additional occurrence and never consumes a count.
  Iterable<DateTime> through(DateTime end) sync* {
    for (final month in _monthsUntil(end)) {
      for (final day in _dates(month.year, month.month).toList()..sort()) {
        final candidate = DateTime(month.year, month.month, day);
        if (candidate.isAfter(end)) return;
        if (!candidate.isBefore(first)) yield candidate;
      }
    }
  }

  bool matches(DateTime day, int count) {
    final years = day.year - first.year;
    final elapsed = annual ? years : years * 12 + day.month - first.month;
    if (day.daysFrom(first) < 0 ||
        elapsed % interval != 0 ||
        annual && !months.contains(day.month) ||
        !_dates(day.year, day.month).contains(day.day)) {
      return false;
    }
    if (count <= 0) return true;
    return through(day).take(count).lastOrNull == day;
  }
}
