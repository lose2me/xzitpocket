import 'dart:convert';
import '../domain/schedule.dart';
import '../domain/values.dart';

/// Native calendars and portable ICS files must agree even for a make-up day
/// outside the normal week, a seasonal time change or an overnight class.
class CalendarEvent {
  const CalendarEvent(this.entry, this.courseId);
  final Occurrence entry;
  final String courseId;
  String get uid => '$courseId-${entry.date.iso}@nexio-schedule';

  static Iterable<CalendarEvent> expand(Schedule s) sync* {
    int count = 0;
    final end = s.dateOf(s.weeks, 7);
    for (var d = s.start.monday; !d.isAfter(end); d = d.addDays(1)) {
      for (final event in s.on(d)) {
        final course = event.course;
        if (course == null) continue;
        if (++count > 30000) throw const FormatException('日历事件过多，请分开导出');
        final id = base64Url.encode(utf8.encode(course.id)).replaceAll('=', '');
        yield CalendarEvent(event, id);
      }
    }
    if (count == 0) throw const FormatException('课表中没有可导出的课程');
  }

  static String native((Schedule, int?) input) {
    final (s, alarm) = input;
    final events = <Json>[];
    for (final item in expand(s)) {
      final e = item.entry;
      events.add({
        'uid': item.uid,
        'title': e.title,
        'location': e.room,
        'teacher': e.teacher,
        'begin': e.start.millisecondsSinceEpoch,
        'end': e.end.millisecondsSinceEpoch,
      });
    }
    final payload = jsonEncode({
      'alarm': alarm?.clamp(0, 1440),
      'events': events,
    });
    if (utf8.encode(payload).length > 8 * 1024 * 1024) {
      throw const FormatException('同步数据过大，请分开导出');
    }
    return payload;
  }
}
