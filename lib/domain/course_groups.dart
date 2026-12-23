import 'package:pinyin_pro_flutter/pinyin_pro_flutter.dart';

import 'course.dart';
import 'schedule.dart';

/// Only the manager groups by course name. Occurrences, notes, exports
/// and deletion of one time slot keep using stable record identifiers.
class CourseGroup {
  CourseGroup._(this.name, this.records) : _key = _NameKey(name);
  final String name;
  final List<CourseRecord> records;
  final _NameKey _key;
  CourseRecord get first => records.first;

  /// Adding a time slot keeps the room and teacher of the latest class.
  CourseRecord get latest {
    Course? latest;
    int ending = 0;
    for (final c in meetings) {
      final end = c.weeks.reduce((a, b) => a > b ? a : b);
      if (end > ending) {
        latest = c;
        ending = end;
      }
    }
    return latest ?? first;
  }

  Iterable<Course> get meetings => records.whereType<Course>();

  String get rooms => _distinct((e) => e.room);
  String get teachers => _distinct((e) => e.teacher);
  String _distinct(String Function(CourseRecord) field) =>
      records.map(field).where((v) => v.isNotEmpty).toSet().join('/');

  bool matches(String query) =>
      query.isEmpty ||
      name.toLowerCase().contains(query) ||
      records.any(
        (c) =>
            c.teacher.toLowerCase().contains(query) ||
            c.room.toLowerCase().contains(query),
      );
}

extension CourseGroups on Schedule {
  List<CourseGroup> groupedCourses() {
    final groups = <String, List<CourseRecord>>{};
    for (final c in allCourses) {
      (groups[c.name] ??= []).add(c);
    }
    final starts = <String, int>{};
    int start(Course c) => starts[c.id] ??=
        c.custom?.start ??
        c.range(lessonsOn(dateOf(c.weeks.first, c.day)))?.start ??
        c.first * 1000;
    int compare(CourseRecord a, CourseRecord b) {
      if (a is! Course) return b is Course ? 1 : a.id.compareTo(b.id);
      if (b is! Course) return -1;
      if (a.day != b.day) return a.day.compareTo(b.day);
      final time = start(a).compareTo(start(b));
      if (time != 0) return time;
      if (a.first != b.first) return a.first.compareTo(b.first);
      if (a.last != b.last) return a.last.compareTo(b.last);
      final week = a.weeks.first.compareTo(b.weeks.first);
      return week != 0 ? week : a.id.compareTo(b.id);
    }

    return [
      for (final e in groups.entries)
        CourseGroup._(e.key, e.value..sort(compare)),
    ]..sort((a, b) => a._key.compareTo(b._key));
  }

  bool containsCourse(String name) => allCourses.any((e) => e.name == name);

  void saveGroup({String? original, required String name, required int color}) {
    final title = name.trim();
    if (title.isEmpty) throw const FormatException('请输入课程名称');
    if (title != original && containsCourse(title)) {
      throw const FormatException('已存在同名课程');
    }
    if (original == null) {
      drafts.add(CourseDraft(name: title, color: color));
      return;
    }
    for (final (i, c) in courses.indexed) {
      if (c.name == original) courses[i] = c.copy(name: title, color: color);
    }
    for (final (i, c) in drafts.indexed) {
      if (c.name == original) drafts[i] = c.copy(name: title, color: color);
    }
  }

  void removeRecords(Set<String> ids) {
    courses.removeWhere((e) => ids.contains(e.id));
    drafts.removeWhere((e) => ids.contains(e.id));
  }

  /// Replace the placeholder only after the editor has validated every day.
  void saveMeetings(List<Course> changes, {String? previousId}) {
    if (changes.isEmpty) return;
    if (previousId != null) {
      removeRecords({previousId});
    } else {
      drafts.removeWhere(
        (d) =>
            d.name == changes.first.name &&
            d.room.isEmpty &&
            d.teacher.isEmpty &&
            d.note.isEmpty &&
            d.weekNotes.isEmpty,
      );
    }
    addAll(changes);
  }
}

/// Android uses the Chinese collator for text runs. Compute a phonetic
/// key once per name and compare numeric runs by magnitude, without
/// converting arbitrarily long course numbers to machine integers.
class _NameKey implements Comparable<_NameKey> {
  static final _runs = RegExp(r'[0-9]+|[^0-9]+');
  static final _han = RegExp(r'[\u3400-\u9fff\uf900-\ufaff]');
  static final _leading = RegExp(r'^0+');
  final String name;
  final List<({int type, String value})> parts;
  _NameKey(this.name)
    : parts = _runs.allMatches(name).map((m) {
        final run = m[0]!;
        final first = run.codeUnitAt(0);
        if (first >= 48 && first <= 57) {
          return (type: 0, value: run.replaceFirst(_leading, ''));
        }
        if (!_han.hasMatch(run)) return (type: 2, value: run.toLowerCase());
        final sound = pinyinString(
          run,
          options: const PinyinOptions(
            toneType: ToneType.none,
            separator: '\x00',
            traditional: true,
            v: true,
          ),
        );
        return (
          type: _han.matchAsPrefix(run) != null ? 1 : 2,
          value: sound.toLowerCase(),
        );
      }).toList();

  @override
  int compareTo(_NameKey other) {
    for (var i = 0; i < parts.length && i < other.parts.length; i++) {
      final a = parts[i], b = other.parts[i];
      if (a.type != b.type) return a.type.compareTo(b.type);
      if (a.type == 0 && a.value.length != b.value.length) {
        return a.value.length.compareTo(b.value.length);
      }
      final cmp = a.value.compareTo(b.value);
      if (cmp != 0) return cmp;
    }
    final size = parts.length.compareTo(other.parts.length);
    return size == 0 ? name.compareTo(other.name) : size;
  }
}
