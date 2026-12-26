import 'dart:convert';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'calendar.dart';
import 'import_target.dart';
import 'share.dart';

/// A document never selects its own overwrite target. The dialog supplies
/// the exact schedule the user saw when they confirmed the name.
class ScheduleDocument {
  const ScheduleDocument(this.preview, {this.calendar, this.json});
  final Schedule preview;
  final String? calendar;
  final Json? json;

  factory ScheduleDocument.shared(
    String source,
    Schedule current, {
    String fallbackName = '分享的课表',
  }) {
    final response = Archive.read(source);
    final raw = object(response['schedule_data']);
    final name = response.str('schedule_name').trim();
    if (name.isNotEmpty) raw['schedule_name'] = name;
    if (raw.str('schedule_name').trim().isEmpty) {
      raw['schedule_name'] = fallbackName;
    }
    return ScheduleDocument(ShareFormat.decode(raw, current), json: raw);
  }

  factory ScheduleDocument.parse(String source, Schedule current) {
    final text = source.trim();
    if (text.startsWith('{')) {
      final raw = Archive.read(text);
      return ScheduleDocument(ShareFormat.decode(raw, current), json: raw);
    }
    if (!RegExp('^BEGIN:VCALENDAR', caseSensitive: false).hasMatch(text)) {
      throw const FormatException('请选择 JSON 或 ICS 课表文件');
    }
    if (text.length > Archive.limit ||
        utf8.encode(text).length > Archive.limit) {
      throw const FormatException('文件不能超过 8 MB');
    }
    return ScheduleDocument(_calendar(text, current, false), calendar: text);
  }

  static Schedule _calendar(String text, Schedule base, bool reuseSemester) {
    final monday = base.start.monday;
    return CalendarFormat.plan(
      text,
      base,
      from: reuseSemester ? monday : null,
      through: reuseSemester ? monday.addDays(base.weeks * 7 - 1) : null,
    ).schedule;
  }

  /// Map clocks to the selected schedule, even if another semester is active.
  /// An empty target takes its range from the first and last usable meeting.
  Schedule prepare(ImportTarget target) {
    final s = target.schedule;
    if (calendar case final text?) {
      final result = _calendar(text, s, !target.fresh);
      if (!target.fresh) result.start = s.start;
      result.rules = [...s.rules];
      result.holidays = [...s.holidays];
      result.smartWeekend = s.smartWeekend;
      result.showInactive = s.showInactive;
      result.options = {...s.options};
      return result;
    }
    final data = json;
    if (data == null) return preview;
    final result = ShareFormat.decode(data, s);
    final settings = object(data['settings']);
    if (!settings.containsKey('smart_weekend')) {
      result.smartWeekend = s.smartWeekend;
    }
    if (!settings.containsKey('show_non_current_week')) {
      result.showInactive = s.showInactive;
    }
    if (!settings.containsKey('teaching_week_reorganizations')) {
      result.rules = [...s.rules];
    }
    if (data['holiday'] == null) {
      result.holidays = [...s.holidays];
      result.options = {...s.options};
    }
    return result;
  }

  static void install(
    Library library,
    String name,
    ImportTarget? overwrite,
    Schedule result,
  ) {
    final title = name.trim();
    if (title.isEmpty || title.runes.length > 80) {
      throw const FormatException('课表名称无效');
    }
    result.routine.validate();
    if (result.courseCount == 0) throw const FormatException('当前课表没有课程');
    final index = library.schedules.indexWhere((s) => s.name == title);
    final current = index < 0 ? null : library.schedules[index];
    if (current != overwrite?.schedule || overwrite?.unchanged == false) {
      throw const FormatException('目标课表已更改，请重新导入');
    }
    result.name = title;
    if (current == null) {
      result.routine.data
        ..remove('id')
        ..['name'] = title;
      library.add(result);
    } else {
      result.folder = current.folder;
      library.schedules[index] = result;
      library.selected = index;
    }
  }
}
