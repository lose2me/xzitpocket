import 'dart:convert';
import '../domain/schedule.dart';
import 'archive.dart';
import 'calendar.dart';
import 'third_party.dart';
import 'plain.dart';
import 'share.dart';

enum FileFormat {
  json('JSON', 'json'),
  calendar('ICS', 'ics'),
  text('文本', 'txt');

  const FileFormat(this.label, this.extension);
  final String label, extension;
  String encode(Schedule s, {int? alarm}) {
    if (s.courseCount == 0 || this != FileFormat.json && s.courses.isEmpty) {
      throw const FormatException('当前课表没有课程');
    }
    return switch (this) {
      FileFormat.json => jsonEncode(ShareFormat.encode(s)),
      FileFormat.calendar => CalendarFormat.encode(s, alarm: alarm),
      FileFormat.text => PlainSchedule.encode(s),
    };
  }
}

enum ImportMode { create, append, replace }

class Transfer {
  static Schedule decode(
    String source,
    Schedule current, {
    bool wakeUpOnly = false,
  }) {
    if (source.length > Archive.limit ||
        utf8.encode(source).length > Archive.limit) {
      throw const FormatException('文件不能超过 8 MB');
    }
    final text = source.trim();
    if (text.startsWith('{')) {
      final lines = const LineSplitter().convert(text);
      if (lines.length >= 5 &&
          lines[0].trimRight().endsWith('}') &&
          lines[1].trimLeft().startsWith('[') &&
          lines[2].trimLeft().startsWith('{')) {
        return ThirdParty.wakeUp(lines, current);
      }
      if (!wakeUpOnly) return ShareFormat.decode(Archive.read(text), current);
    }
    if (wakeUpOnly) throw const FormatException('请选择 WakeUp 课表文件');
    if (text.startsWith('BEGIN:VCALENDAR')) {
      return CalendarFormat.decode(text, current);
    }
    return PlainSchedule.decode(text, current);
  }

  /// Validation precedes mutation. Appending uses the receiving schedule's
  /// week numbers and bell times. Replacing keeps its folder and identity.
  static void apply(Library library, Schedule source, ImportMode mode) {
    source.routine.validate();
    final active = library.active;
    switch (mode) {
      case ImportMode.create:
        library.add(source);
      case ImportMode.append:
        if (source.courses.any(
          (c) =>
              c.custom == null && c.last > active.routine.count ||
              c.weeks.any((w) => w > active.weeks),
        )) {
          throw const FormatException('当前课表的周数或节次不足，请新建课表');
        }
        active.addAll(source.allCourses);
      case ImportMode.replace:
        source.name = active.name;
        source.folder = active.folder;
        library.schedules[library.selected] = source;
    }
  }
}
