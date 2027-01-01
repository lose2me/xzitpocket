import 'dart:convert';
import '../domain/messages.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'calendar.dart';
import 'import_target.dart';
import 'share.dart';
import 'third_party.dart';

enum ScheduleProvider { wakeUp, starLink }

/// A document never selects its own overwrite target. The dialog supplies
/// the exact schedule the user saw when they confirmed the name.
class ScheduleDocument {
  const ScheduleDocument(this.preview, {this.calendar})
    : json = null,
      provider = null;
  ScheduleDocument._exchange(Json data, Schedule current, {this.provider})
    : preview = ShareFormat.decode(data, current),
      json = data,
      calendar = null;
  final Schedule preview;
  final String? calendar;
  final Json? json;
  final ScheduleProvider? provider;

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
    return ScheduleDocument._exchange(raw, current);
  }

  factory ScheduleDocument.starLink(
    String source,
    Schedule current, {
    Messages labels = const Messages(),
  }) => ScheduleDocument._exchange(
    ThirdParty.starLink(source, labels: labels),
    current,
    provider: ScheduleProvider.starLink,
  );

  factory ScheduleDocument.parse(
    String source,
    Schedule current, {
    bool wakeUpOnly = false,
  }) {
    final text = source.trim();
    if (text.startsWith('{')) {
      // WakeUp exports five JSON records, one per line. A normal JSON
      // document may use pretty printing, so a newline alone is ambiguous.
      final lines = LineSplitter.split(text).take(5).toList();
      if (lines.length == 5 &&
          lines[0].trimRight().endsWith('}') &&
          lines[1].trimLeft().startsWith('[') &&
          lines[2].trimLeft().startsWith('{')) {
        Archive.checkSize(source);
        return ScheduleDocument._exchange(
          ThirdParty.wakeUp(lines),
          current,
          provider: ScheduleProvider.wakeUp,
        );
      }
      if (!wakeUpOnly) {
        return ScheduleDocument._exchange(Archive.read(source), current);
      }
    }
    if (wakeUpOnly) throw const FormatException('请选择 WakeUp 课表文件');
    if (!RegExp('^BEGIN:VCALENDAR', caseSensitive: false).hasMatch(text)) {
      throw const FormatException('请选择 JSON、ICS 或 WakeUp 课表文件');
    }
    Archive.checkSize(source);
    return ScheduleDocument(_calendar(text, current, false), calendar: text);
  }

  static Schedule _calendar(String text, Schedule base, bool reuseSemester) {
    final dates = reuseSemester ? base.termDates : null;
    return CalendarFormat.plan(
      text,
      base,
      from: dates?.$1,
      through: dates?.$2,
    ).schedule;
  }

  /// Map clocks to the selected schedule, even if another semester is active.
  /// An empty target takes its range from the first and last usable meeting.
  Schedule prepare(ImportTarget target) {
    final s = target.schedule;
    if (calendar case final text?) {
      final result = _calendar(text, s, !target.fresh);
      if (!target.fresh) result.start = s.start;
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
