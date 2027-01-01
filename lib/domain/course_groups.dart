import 'course.dart';
import 'schedule.dart';

/// Only the manager groups by course name. Occurrences, notes, exports
/// and deletion of one time slot keep using stable record identifiers.
class CourseGroup {
  CourseGroup._(this.name, this.records);
  final String name;
  final List<CourseRecord> records;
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
  Map<String, CourseGroup> groupedCourses() {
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

    return {
      for (final e in groups.entries)
        e.key: CourseGroup._(e.key, e.value..sort(compare)),
    };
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

/// Each non-numeric run is compared as a whole so contractions (for example
/// 重庆) get the same treatment as in Android's Chinese collator.
typedef Collate = Future<List<int>> Function(List<String> words);

final _runs = RegExp(r'(\p{Nd}+)|[^\p{Nd}]+', unicode: true);
final _leadingZeros = RegExp('^0+');

Future<List<String>> sortCourseNames(
  List<String> names,
  Collate collate,
) async {
  if (names.length < 2) return names;
  final ids = <String, int>{};
  final parts = [
    for (final name in names)
      [
        for (final match in _runs.allMatches(name))
          (
            id: ids.putIfAbsent(match[0]!, () => ids.length),
            number: match[1]?.replaceFirst(_leadingZeros, ''),
          ),
      ],
  ];
  final ranks = await collate(ids.keys.toList());
  int compare(int i, int j) {
    final left = parts[i], right = parts[j];
    for (var k = 0; k < left.length && k < right.length; k++) {
      final a = left[k], b = right[k];
      final x = a.number, y = b.number;
      final int delta;
      if (x != null && y != null) {
        // Long course numbers can exceed the platform integer range.
        if (x.length != y.length) return x.length - y.length;
        delta = x.compareTo(y);
      } else {
        delta = ranks[a.id] - ranks[b.id];
      }
      if (delta != 0) return delta;
    }
    // Keep the original order for equal keys (e.g. 体育2 and 体育02).
    return left.length == right.length ? i - j : left.length - right.length;
  }

  final indices = List.generate(names.length, (i) => i)..sort(compare);
  return [for (final i in indices) names[i]];
}
