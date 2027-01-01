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
part 'calendar_import.dart';
part 'calendar_zone.dart';

enum CalendarSource { exchange, file, calDav }

/// Calendar exchange uses civil dates. Write actual occurrences (including
/// timetable changes and holidays), not an optimistic weekly recurrence.
class CalendarFormat {
  // An explicit range is limited to 100 weeks. An existing semester may
  // also include pauses between its teaching weeks.
  static bool validRange(DateTime start, DateTime end, {Schedule? term}) =>
      end.daysFrom(start) >= 0 &&
      (end.daysFrom(start.monday) < 700 ||
          term != null && term.weeks <= 100 && term.termDates == (start, end));

  static const _product = '-//Nexio Schedule//Course Schedule//CN';
  static final _bar = RegExp('[｜|]');

  // Current Nexio files use a divider, even when only one half is present.
  // Previous releases also carried the fields separately.
  static (String, String) _place(
    _CalendarSeries series, {
    required bool legacy,
  }) {
    final event = series.fields;
    final raw = event.str('LOCATION');
    final bar = raw.indexOf(_bar);
    if (bar >= 0) {
      return (raw.substring(0, bar).trim(), raw.substring(bar + 1).trim());
    }
    if (!legacy) return ('', '');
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
  }) => plan(
    text,
    current,
    from: from,
    through: through,
    includeAllDay: includeAllDay,
    source: CalendarSource.exchange,
  ).schedule;

  static CalendarImport plan(
    String text,
    Schedule current, {
    DateTime? from,
    DateTime? through,
    bool includeAllDay = false,
    CalendarSource source = CalendarSource.file,
    bool? deriveTerm,
  }) {
    final derive =
        deriveTerm ?? (source == CalendarSource.file && from == null);
    final term = !derive && source != CalendarSource.exchange ? current : null;
    if (from != null &&
        through != null &&
        !validRange(from, through, term: term)) {
      throw const FormatException('请选择不超过 100 周的日期范围');
    }
    final meta = <String, dynamic>{};
    final events = <_CalendarSeries>[];
    _CalendarSeries? event;
    var zones = <String, _VTimeZone>{};
    _VTimeZone? definition;
    bool skip = false, legacy = false;
    for (final raw in const LineSplitter().convert(
      text.replaceAll(RegExp(r'\r?\n[ \t]'), ''),
    )) {
      final i = _valueSeparator(raw);
      if (i < 1) continue;
      final parts = raw.substring(0, i).split(';');
      final key = parts.first.toUpperCase();
      final value = raw.substring(i + 1);
      if (key == 'BEGIN' && value.toUpperCase() == 'VTIMEZONE') {
        definition = _VTimeZone();
        continue;
      }
      if (definition != null) {
        if (key == 'END' && value.toUpperCase() == 'VTIMEZONE') {
          zones[definition.name] = definition;
          definition = null;
        } else {
          definition.add(key, value);
        }
        continue;
      }
      if (key == 'BEGIN' && value.toUpperCase() == 'VEVENT') {
        event = _CalendarSeries(legacy: legacy, zones: zones);
        skip = false;
        continue;
      }
      if (key == 'END' && value.toUpperCase() == 'VEVENT') {
        if (event == null) continue;
        if (events.length >= 30000) throw const FormatException('日历课程超出学期范围');
        events.add(event);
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
          zones = {};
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
          if (source == CalendarSource.exchange || !key.startsWith('X-')) {
            event.fields[key] = _unescape(value);
          }
        }
      }
    }

    if (event != null || events.isEmpty) {
      throw const FormatException('未找到有效的日历课程，或事件数量超出限制');
    }
    return CalendarImport._expand(
      _resolve(events),
      current,
      meta,
      from: from,
      through: through,
      includeAllDay: includeAllDay,
      source: source,
      deriveTerm: derive,
    );
  }

  static Iterable<_CalendarSeries> _resolve(
    List<_CalendarSeries> events,
  ) sync* {
    // CalDAV can return multiple revisions in arbitrary order. A cancelled
    // exception has no DTSTART, but still removes its original instance.
    final revisions = <(String, String), _CalendarSeries>{};
    for (final e in events) {
      if (e.uid.isEmpty) continue;
      final key = (e.uid, e.recurrence);
      final old = revisions[key];
      if (old == null || e.sequence > old.sequence) revisions[key] = e;
    }
    for (final e in revisions.values) {
      if (e.recurrence.isEmpty) continue;
      final parent = revisions[(e.uid, '')];
      if (parent != null) e.inherit(parent);
    }
    for (final e in events) {
      if (e.uid.isEmpty || identical(e, revisions[(e.uid, e.recurrence)])) {
        yield e;
      }
    }
  }
}
