import 'dart:convert';
import 'dart:math';
import 'messages.dart';

typedef Json = Map<String, dynamic>;
const days = ['一', '二', '三', '四', '五', '六', '日'];
const periods = ['上午', '下午', '晚上'];
const periodKeys = ['morning', 'afternoon', 'evening'];
const palette = [
  0xff4caf50,
  0xff2196f3,
  0xffff9800,
  0xfff44336,
  0xffe6b422,
  0xffe91e63,
  0xff00bcd4,
  0xff3f51b5,
  0xffab47bc,
  0xff009688,
  0xff673ab7,
];

String newId() {
  final r = Random.secure();
  final bytes = List.generate(16, (_) => r.nextInt(256));
  bytes[6] = bytes[6] & 15 | 64;
  bytes[8] = bytes[8] & 63 | 128;
  return [
    for (int i = 0; i < 16; i++)
      '${[4, 6, 8, 10].contains(i) ? '-' : ''}${bytes[i].toRadixString(16).padLeft(2, '0')}',
  ].join();
}

Json object(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<Json> objects(Object? value) =>
    value is List ? value.whereType<Map>().map(object).toList() : [];

/// Rows are read by the model factories. Validate the entire list before
/// importing it, reusing the typed maps already produced by jsonDecode.
List<Json> records(Object? value) {
  if (value == null) return [];
  if (value is! List || value.any((item) => item is! Map)) {
    throw const FormatException('备份中的记录列表已损坏');
  }
  return value.map((item) => item is Json ? item : object(item)).toList();
}

List<String> strings(Object? value) {
  if (value == null) return [];
  if (value is! List || value.any((item) => item is! String)) {
    throw const FormatException('备份中的名称列表已损坏');
  }
  return value.cast<String>();
}

List<int> numbers(Object? value) => value is List
    ? value
          .whereType<num>()
          .where((e) => e.isFinite)
          .map((e) => e.toInt())
          .toList()
    : [];
Object? unpack(Object? value) => value is String ? decodeJson(value) : value;

/// Older backups embed JSON strings inside another document. Validate both
/// levels, including floating point overflow accepted by the JSON decoder.
Object? decodeJson(String text) => jsonDecode(
  text,
  reviver: (_, value) {
    if (value is num && !value.isFinite) {
      throw const FormatException('数值超出范围');
    }
    return value;
  },
);

bool isInteger(Object? value) =>
    value is num && value.isFinite && value == value.toInt();

extension ReadValues on Json {
  String str(String key, [String fallback = '']) =>
      this[key] is String ? this[key] as String : fallback;
  int integer(String key, [int fallback = 0]) => switch (this[key]) {
    final num n when n.isFinite => n.toInt(),
    final String s => int.tryParse(s) ?? fallback,
    _ => fallback,
  };
  double real(String key, [double fallback = 0]) => switch (this[key]) {
    final num n when n.isFinite => n.toDouble(),
    _ => fallback,
  };
  bool flag(String key, [bool fallback = false]) =>
      this[key] is bool ? this[key] as bool : fallback;
}

String digits(int n) => n.toString().padLeft(2, '0');
String hm(int minutes) =>
    '${digits(minutes % 1440 ~/ 60)}:${digits(minutes % 60)}';

// Clock fields use ASCII digits. int.tryParse also accepts signs and spaces.
int? _decimal(String text, int start, int end) {
  var value = 0;
  for (var i = start; i < end; i++) {
    final digit = text.codeUnitAt(i) - 0x30;
    if (digit < 0 || digit > 9) return null;
    value = value * 10 + digit;
  }
  return value;
}

int? parseHm(String? text) {
  if (text == null) return null;
  final value = text.trim();
  final colon = value.length - 3;
  if ((colon != 1 && colon != 2) || value[colon] != ':') return null;
  final hour = _decimal(value, 0, colon);
  final minute = _decimal(value, colon + 1, value.length);
  if (hour == null || hour >= 24 || minute == null || minute >= 60) return null;
  return hour * 60 + minute;
}

String limited(String s, [int n = 50]) {
  final text = s.trim();
  return text.length <= n ? text : String.fromCharCodes(text.runes.take(n));
}

DateTime? parseDate(Object? text) {
  if (text is! String) return null;
  // Local dates use yyyy-MM-dd. Earlier exports also use / and single digits.
  final value = text.trim();
  if (value.length < 8 || value.length > 10) return null;
  bool separator(int i) => value[i] == '-' || value[i] == '/';
  final monthEnd = separator(6) ? 6 : 7;
  final dayLength = value.length - monthEnd - 1;
  if (!separator(4) || !separator(monthEnd) || dayLength < 1 || dayLength > 2) {
    return null;
  }
  final y = _decimal(value, 0, 4);
  final m = _decimal(value, 5, monthEnd);
  final d = _decimal(value, monthEnd + 1, value.length);
  if (y == null || y < 1000 || m == null || d == null) return null;
  final date = DateTime(y, m, d);
  return date.month == m && date.day == d ? date : null;
}

extension CivilDate on DateTime {
  /// For ordering calendar dates only. Durations still use [daysFrom].
  int get dayKey => year * 10000 + month * 100 + day;

  bool sameDate(DateTime other) =>
      year == other.year && month == other.month && day == other.day;
  DateTime get date => DateTime(year, month, day);
  DateTime addDays(int n) => DateTime(year, month, day + n);
  DateTime get monday => addDays(1 - weekday);
  // Count civil days even when the local day lasts 23 or 25 hours.
  int daysFrom(DateTime other) => DateTime.utc(
    year,
    month,
    day,
  ).difference(DateTime.utc(other.year, other.month, other.day)).inDays;
  String get iso => '$year-${digits(month)}-${digits(day)}';
  String get shortDate => '${digits(month)}/${digits(day)}';
  String get chineseDate => '$month月$day日 周${days[weekday - 1]}';
  DateTime at(int minutes) => DateTime(year, month, day, 0, minutes);
}

class Span {
  const Span(this.start, this.end)
    : assert(start >= 0 && start < 1440 && end > start);
  final int start, end;
  static Span? parse(String text, {bool overnight = false}) {
    final parts = text.split('-');
    if (parts.length != 2) return null;
    return fromClocks(parts.first, parts.last, overnight: overnight);
  }

  static Span? fromClocks(String start, String end, {bool overnight = false}) {
    final s = parseHm(start), e = parseHm(end);
    if (s == null || e == null || !overnight && e <= s) return null;
    return Span(s, e <= s ? e + 1440 : e);
  }

  bool get overnight => end >= 1440;
  int get duration => end - start;
  bool intersects(Span other) => start < other.end && other.start < end;
  String get label => '${hm(start)} - ${overnight ? '次日' : ''}${hm(end)}';
  @override
  String toString() => '${hm(start)}-${hm(end)}';
}

String weekLabel(
  Iterable<int> values, {
  String Function(String, List<Object>)? format,
  String separator = '、',
}) {
  final fmt = format ?? const Messages().fmt;
  final w = values.toSet().toList()..sort();
  final groups = <String>[];
  for (int i = 0; i < w.length;) {
    int j = i;
    final step =
        i + 2 < w.length && w[i + 1] == w[i] + 2 && w[i + 2] == w[i] + 4
        ? 2
        : 1;
    while (j + 1 < w.length && w[j + 1] == w[j] + step) {
      j++;
    }
    final template = switch ((i == j, step, w[i].isOdd)) {
      (true, _, _) => '%d周',
      (_, 2, true) => '%d-%d周 (单周)',
      (_, 2, false) => '%d-%d周 (双周)',
      _ => '%d-%d周',
    };
    groups.add(fmt(template, [w[i], if (i != j) w[j]]));
    i = j + 1;
  }
  return groups.join(separator);
}
