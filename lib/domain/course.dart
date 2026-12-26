import 'dart:convert';
import 'routine.dart';
import 'values.dart';

/// Same UTF-8 FNV-1a and unsigned shift as the Android palette. Only used
/// when a course has no explicit color, independent of import order or day.
int courseColor(String name) {
  final key = name.trim();
  if (key.isEmpty) return palette.first;
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(key)) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  return palette[(hash >>> 1) % palette.length];
}

/// All course records belong in backups and in the course manager. Only a
/// scheduled [Course] can appear on a timeline or produce a reminder.
sealed class CourseRecord {
  CourseRecord({
    String? id,
    required this.name,
    this.room = '',
    this.teacher = '',
    int? color,
    this.note = '',
    Map<int, String> weekNotes = const {},
    int? modified,
  }) : color = color ?? courseColor(name),
       id = id == null || id.isEmpty ? newId() : id,
       weekNotes = Map.unmodifiable(weekNotes),
       modified = modified ?? DateTime.now().millisecondsSinceEpoch;

  CourseRecord._read(Json j)
    : this(
        id: j.str('id'),
        name: limited(j.str('name'), 200),
        teacher: limited(j.str('teacher'), 150),
        room: limited(j.str('classroom', j.str('position')), 200),
        color: _savedColor(j['colorRes']) ?? _savedColor(j['color']),
        note: limited(j.str('note')),
        weekNotes: _notes(j),
        modified: j.integer(
          'lastModified',
          DateTime.now().millisecondsSinceEpoch,
        ),
      );

  static int? _savedColor(Object? value) => switch (value) {
    int v => v.toUnsigned(32),
    String v => int.tryParse(v)?.toUnsigned(32),
    _ => null,
  };

  final String id, name, room, teacher, note;
  final int color, modified;
  final Map<int, String> weekNotes;
  String get title => name.trim().isEmpty ? '特殊课程' : name;
  // The Android version groups names by Kotlin String.hashCode. Use UTF-16
  // code units and signed 32-bit overflow, including for non-BMP characters.
  int get tone =>
      name.codeUnits.fold<int>(0, (h, c) => (31 * h + c).toSigned(32)) % 3;

  static Map<int, String> _notes(Json j) {
    final notes = <int, String>{};
    for (final e in object(j['weekNotes']).entries) {
      final id = int.tryParse(e.key);
      if (id != null &&
          id > 0 &&
          e.value is String &&
          e.value.trim().isNotEmpty) {
        notes[id] = limited(e.value);
      }
    }
    return notes;
  }

  CourseRecord copy({String? id, String? name, int? color});
  Json get _timing;
  Json toJson() => {
    'id': id,
    'name': name,
    'teacher': teacher,
    'classroom': room,
    ..._timing,
    'colorRes': color,
    'note': note,
    'weekNotes': {for (final e in weekNotes.entries) '${e.key}': e.value},
    'lastModified': modified,
  };

  factory CourseRecord.fromJson(Json j, {int total = 20}) {
    if (j.str('name').trim().isEmpty) throw const FormatException('缺少课程名称');
    return CourseDraft.matches(j)
        ? CourseDraft._read(j)
        : Course.fromJson(j, total: total);
  }
}

/// CMP writes this exact all-zero tuple for a course created without a
/// meeting. A partial tuple is still an invalid scheduled course.
final class CourseDraft extends CourseRecord {
  CourseDraft({
    super.id,
    required super.name,
    super.room,
    super.teacher,
    super.color,
    super.note,
    super.weekNotes,
    super.modified,
  });
  CourseDraft._read(super.j) : super._read();

  static const _unset = {
    'dayOfWeek': 0,
    'startSection': 0,
    'endSection': 0,
    'startWeek': 0,
    'endWeek': 0,
  };
  static bool matches(Json j) =>
      _unset.keys.every((key) => j[key] == 0) &&
      (!j.containsKey('weekType') || j['weekType'] == 0) &&
      (!j.containsKey('isCustomTime') || j['isCustomTime'] == false) &&
      !j.containsKey('startTotalMinutes') &&
      !j.containsKey('endTotalMinutes') &&
      [
        'customStartTime',
        'customEndTime',
      ].every((k) => j[k] == null || j[k] == '') &&
      ['selectedWeeks', 'weeks'].every(
        (k) => !j.containsKey(k) || j[k] is List && (j[k] as List).isEmpty,
      );

  @override
  Json get _timing => {
    ..._unset,
    'weekType': 0,
    'selectedWeeks': <int>[],
    'isCustomTime': false,
  };
  @override
  CourseDraft copy({String? id, String? name, int? color}) => CourseDraft(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    room: room,
    teacher: teacher,
    note: note,
    weekNotes: weekNotes,
  );
}

final class Course extends CourseRecord {
  Course({
    super.id,
    required super.name,
    required this.day,
    required Iterable<int> weeks,
    super.room,
    super.teacher,
    this.first = 1,
    this.last = 1,
    this.custom,
    super.color,
    super.note,
    super.weekNotes,
    super.modified,
  }) : weeks = Set.unmodifiable(weeks);

  Course._read(
    super.j,
    this.day,
    this.first,
    this.last,
    Set<int> weeks,
    this.custom,
  ) : weeks = Set.unmodifiable(weeks),
      super._read();
  final int day, first, last;
  final Set<int> weeks;
  final Span? custom;

  String get section =>
      custom?.label ?? (first == last ? '第$first节' : '第$first-$last节');
  String noteAt(int week) => weekNotes[week] ?? note;
  Span? range(List<Lesson> lessons) =>
      custom ?? sectionRange(lessons, first, last);

  static Span? sectionRange(List<Lesson> lessons, int first, int last) {
    if (last > lessons.length || first < 1 || first > last) return null;
    final s = lessons[first - 1].span.start, e = lessons[last - 1].span.end;
    return s < e ? Span(s, e) : null;
  }

  @override
  Course copy({
    String? id,
    String? name,
    int? color,
    int? day,
    Iterable<int>? weeks,
    int? first,
    int? last,
    String? note,
    Map<int, String>? weekNotes,
    Span? custom,
  }) => Course(
    id: id ?? this.id,
    name: name ?? this.name,
    room: room,
    teacher: teacher,
    day: day ?? this.day,
    first: first ?? this.first,
    last: last ?? this.last,
    weeks: weeks ?? this.weeks,
    custom: custom ?? this.custom,
    color: color ?? this.color,
    note: note ?? this.note,
    weekNotes: weekNotes ?? this.weekNotes,
  );

  @override
  Json get _timing {
    final list = weeks.toList()..sort();
    return {
      'dayOfWeek': day,
      if (custom == null) ...{'startSection': first, 'endSection': last},
      'selectedWeeks': list,
      'startWeek': list.first,
      'endWeek': list.last,
      'weekType': 0,
      'isCustomTime': custom != null,
      if (custom != null) ...{
        'customStartTime': hm(custom!.start),
        'customEndTime': hm(custom!.end),
      },
    };
  }

  factory Course.fromJson(Json j, {int total = 20}) {
    Never invalid() =>
        throw FormatException('课程「${j.str('name')}」的日期、时间或周次不正确');

    int field(String key, [int? fallback]) {
      if (!j.containsKey(key) && fallback != null) return fallback;
      if (!isInteger(j[key])) invalid();
      return j.integer(key);
    }

    if (j.str('name').trim().isEmpty) throw const FormatException('缺少课程名称');
    if (j.containsKey('isCustomTime') && j['isCustomTime'] is! bool) invalid();
    final day = field(j.containsKey('dayOfWeek') ? 'dayOfWeek' : 'day');
    // Old writers emitted missing, zero, or stale section indices for
    // custom times. Always use their explicit clock times instead.
    final byTime = j.flag('isCustomTime');
    final first = byTime ? 1 : field('startSection');
    final last = byTime ? 1 : field('endSection');
    final selected = j.containsKey('selectedWeeks')
        ? j['selectedWeeks']
        : j.containsKey('weeks')
        ? j['weeks']
        : const [];
    if (selected is! List || !selected.every(isInteger)) invalid();
    final w = numbers(selected).toSet();
    final type = field('weekType', 0);
    final start = field('startWeek', 1);
    final end = field('endWeek', w.isEmpty ? total : 100);
    if (selected.length != w.length ||
        type < 0 ||
        type > 2 ||
        start < 1 ||
        end < start ||
        end > 100) {
      invalid();
    }
    if (w.isEmpty) {
      for (int i = start; i <= end; i++) {
        if (type == 0 || type == 1 && i.isOdd || type == 2 && i.isEven) {
          w.add(i);
        }
      }
    }
    final custom = byTime
        ? Span.parse(
            "${j.str('customStartTime')}-${j.str('customEndTime')}",
            overnight: true,
          )
        : null;
    if (day < 1 ||
        day > 7 ||
        w.isEmpty ||
        w.any((n) => n < 1 || n > 100) ||
        (byTime ? custom == null : (first < 1 || last < first || last > 36))) {
      invalid();
    }
    return Course._read(j, day, first, last, w, custom);
  }
}
