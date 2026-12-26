import 'dart:convert';
import 'package:timezone/timezone.dart' as tz;
import '../domain/course.dart';
import '../domain/routine.dart';
import '../domain/recurrence.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'share.dart';
import 'time_zones.dart';
import 'calendar_export.dart';

part 'calendar_dates.dart';

/// Calendar exchange uses civil dates. Write actual occurrences (including
/// timetable changes and holidays), not an optimistic weekly recurrence.
class CalendarFormat {
  static const _product = '-//Nexio Schedule//Course Schedule//CN';
  static final _bar = RegExp('[｜|]');

  // Current Nexio files use a divider, even when only one half is present.
  // Previous releases also carried the fields separately.
  static (String, String) _place(_CalendarSeries series) {
    final event = series.fields;
    final raw = event.str('LOCATION');
    final bar = raw.indexOf(_bar);
    if (bar >= 0) {
      return (raw.substring(0, bar).trim(), raw.substring(bar + 1).trim());
    }
    if (event.containsKey('X-NEXIO-CLASSROOM') ||
        event.containsKey('X-NEXIO-TEACHER')) {
      return (
        event.str('X-NEXIO-CLASSROOM').trim(),
        event.str('X-NEXIO-TEACHER').trim(),
      );
    }
    // The legacy exporter wrote a leading space for teacher-only classes.
    if (raw.startsWith(' ')) return ('', raw.trim());
    final split = raw.indexOf(' ');
    if (series.legacy && split > 0 && !raw.endsWith(' ')) {
      return (raw.substring(0, split), raw.substring(split + 1).trim());
    }
    return (raw.trim(), '');
  }

  // Parameters such as ALTREP="https://..." can contain the delimiter.
  static int _valueSeparator(String line) {
    bool quoted = false;
    for (var i = 0; i < line.length; i++) {
      final c = line.codeUnitAt(i);
      if (c == 34) quoted = !quoted;
      if (!quoted && c == 58) return i;
    }
    return -1;
  }

  static String _stamp(DateTime d) =>
      '${d.iso.replaceAll('-', '')}T${digits(d.hour)}${digits(d.minute)}${digits(d.second)}';
  static String _escape(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll(RegExp(r'\r\n?|\n'), r'\n');
  static String _unescape(String s) => s.replaceAllMapped(
    RegExp(r'\\([nN,;\\])'),
    (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!,
  );
  static String _fold(String line) {
    if (line.length <= 18) return line;
    final out = StringBuffer();
    int bytes = 0;
    for (final rune in line.runes) {
      final length = rune < 128
          ? 1
          : rune < 2048
          ? 2
          : rune < 65536
          ? 3
          : 4;
      if (bytes + length > 75) {
        out.write('\r\n ');
        bytes = 1;
      }
      bytes += length;
      out.writeCharCode(rune);
    }
    return out.toString();
  }

  static String encode(Schedule s, {int? alarm}) {
    final out = StringBuffer();
    void add(String line) => out.write('${_fold(line)}\r\n');
    add('BEGIN:VCALENDAR');
    add('VERSION:2.0');
    add('PRODID:$_product');
    add('CALSCALE:GREGORIAN');
    add('X-WR-CALNAME:${_escape(s.name)}');
    add('X-NEXIO-START:${s.start.iso}');
    add('X-NEXIO-WEEKS:${s.weeks}');
    final stamp = '${_stamp(DateTime.now().toUtc())}Z';
    for (final item in CalendarEvent.expand(s)) {
      final o = item.entry;
      final course = o.course!;
      final id = item.courseId;
      add('BEGIN:VEVENT');
      add('UID:${item.uid}');
      add('DTSTAMP:$stamp');
      add('DTSTART:${_stamp(o.start)}');
      add('DTEND:${_stamp(o.end)}');
      add('SUMMARY:${_escape(o.title)}');
      if (o.room.isNotEmpty || o.teacher.isNotEmpty) {
        add('LOCATION:${_escape('${o.room.trim()}｜${o.teacher.trim()}')}');
        add('X-NEXIO-CLASSROOM:${_escape(o.room)}');
        add('X-NEXIO-TEACHER:${_escape(o.teacher)}');
      }
      if (course.custom != null) {
        add('X-NEXIO-CUSTOM-START:${hm(o.span.start)}');
        add('X-NEXIO-CUSTOM-END:${hm(o.span.end)}');
      }
      add('X-NEXIO-COURSE:$id');
      add('X-NEXIO-COLOR:${o.color}');
      if (o.note.isNotEmpty) add('DESCRIPTION:${_escape(o.note)}');
      if (alarm != null) {
        add('BEGIN:VALARM');
        add('TRIGGER:-PT${alarm.clamp(0, 1440)}M');
        add('ACTION:DISPLAY');
        add('DESCRIPTION:${_escape(o.title)}');
        add('END:VALARM');
      }
      add('END:VEVENT');
    }
    add('END:VCALENDAR');
    return out.toString();
  }

  static Schedule decode(
    String text,
    Schedule current, {
    DateTime? from,
    DateTime? through,
    bool includeAllDay = true,
  }) {
    final exceptions = <String, Set<int>>{};
    final meta = <String, dynamic>{};
    final events = <_CalendarSeries>[];
    _CalendarSeries? event;
    bool skip = false, legacy = false;
    for (final raw in const LineSplitter().convert(
      text.replaceAll(RegExp(r'\r?\n[ \t]'), ''),
    )) {
      final i = _valueSeparator(raw);
      if (i < 1) continue;
      final parts = raw.substring(0, i).split(';');
      final key = parts.first.toUpperCase();
      final value = raw.substring(i + 1);
      if (key == 'BEGIN' && value.toUpperCase() == 'VEVENT') {
        event = _CalendarSeries(legacy: legacy);
        skip = false;
        continue;
      }
      if (key == 'END' && value.toUpperCase() == 'VEVENT') {
        if (event == null) continue;
        final fields = event.fields;
        final uid = fields.str('UID');
        if (uid.isNotEmpty && fields.str('RECURRENCE-ID').isNotEmpty) {
          final original = _CalendarTime.parse(
            fields.str('RECURRENCE-ID'),
            event.originalZone ?? event.zone,
          );
          exceptions
              .putIfAbsent(uid, () => {})
              .add(original.local.millisecondsSinceEpoch);
        }
        if (fields.str('STATUS').toUpperCase() != 'CANCELLED' &&
            fields.containsKey('DTSTART') &&
            fields.str('SUMMARY').trim().isNotEmpty &&
            (includeAllDay || !event.start.allDay)) {
          events.add(event);
        }
        event = null;
        skip = false;
        continue;
      }
      if ((key == 'BEGIN' || key == 'END') && value.toUpperCase() == 'VALARM') {
        skip = key == 'BEGIN';
        continue;
      }
      if (skip) continue;
      if (event == null) {
        if (key == 'BEGIN' && value.toUpperCase() == 'VCALENDAR') {
          legacy = false;
        }
        if (key == 'PRODID') legacy = value == _product;
        if (key.startsWith('X-')) meta[key] = _unescape(value);
      } else {
        final zone = parts
            .where((p) => p.toUpperCase().startsWith('TZID='))
            .firstOrNull
            ?.substring(5);
        if (key == 'RECURRENCE-ID') event.originalZone = zone;
        if (key == 'DTSTART') event.zone = zone;
        if (key == 'DTEND') event.endZone = zone;
        if (key == 'EXDATE' || key == 'RDATE') {
          final target = key == 'EXDATE' ? event.excluded : event.extra;
          for (final item in value.split(',')) {
            if (item.trim().isNotEmpty) target.add((value: item, zone: zone));
          }
        } else {
          event.fields[key] = _unescape(value);
        }
      }
    }
    if (events.isEmpty || events.length > 30000) {
      throw const FormatException('未找到有效的日历课程，或事件数量超出限制');
    }
    final earliest = events
        .map((e) => e.start.local)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final inTerm =
        current.weekAt(earliest) >= 1 &&
        current.weekAt(earliest) <= current.weeks;
    final start =
        from ??
        parseDate(meta['X-NEXIO-START']) ??
        (inTerm ? current.start : earliest.monday);
    final s = Schedule(
      start: start,
      name: limited(meta.str('X-WR-CALNAME', 'ICS 导入课表'), 80),
      weeks: through != null
          ? (through.daysFrom(start.monday) ~/ 7 + 1).clamp(1, 100)
          : meta.integer('X-NEXIO-WEEKS', current.weeks).clamp(1, 100),
      routine: Routine(current.routine.toJson()),
    );
    final groups = <String, Course>{};
    final colors = <String, int>{};
    int count = 0;
    for (final series in events) {
      final e = series.fields;
      final name = e.str('SUMMARY').trim();
      final (room, teacher) = _place(series);
      final note = limited(e.str('DESCRIPTION'));
      for (final day in series.occurrences(
        s.weeks,
        from: from,
        through: through,
        replaced: e.containsKey('RECURRENCE-ID')
            ? null
            : exceptions[e.str('UID')],
      )) {
        final span = series.spanFor(day);
        final week = s.weekAt(day);
        if (week < 1 || week > 100 || ++count > 30000) {
          throw const FormatException('日历课程超出学期范围');
        }
        if (week > s.weeks) s.weeks = week;
        final key = jsonEncode([
          e.str('X-NEXIO-COURSE'),
          name,
          room,
          teacher,
          day.weekday,
          span.toString(),
          series.custom != null,
        ]);
        final c = groups[key];
        if (c != null) {
          groups[key] = c.copy(
            weeks: {...c.weeks, week},
            weekNotes: {...c.weekNotes, if (c.note != note) week: note},
          );
        } else {
          groups[key] = Course.fromJson({
            'name': name,
            'classroom': room,
            'teacher': teacher,
            'dayOfWeek': day.weekday,
            'selectedWeeks': [week],
            'colorRes': e.integer(
              'X-NEXIO-COLOR',
              colors.putIfAbsent(
                name,
                () => palette[colors.length % palette.length],
              ),
            ),
            'note': note,
            ...ShareFormat.slotFields(
              span,
              s.routine.lessons(day),
              custom: series.custom != null,
            ),
          });
        }
      }
    }
    if (groups.isEmpty) throw const FormatException('没有符合条件的课程');
    s.addAll(groups.values);
    return s;
  }
}
