part of 'calendar.dart';

typedef _Meeting = ({_CalendarSeries event, DateTime day, Span span});

/// A read-only preview. A CalDAV collection may mix classes with birthdays,
/// invalid events or unsupported recurrences. Keep the counts for review.
class CalendarImport {
  CalendarImport._(
    this.schedule,
    this.occurrences,
    this.allDay,
    this.cancelled,
    this.unsupported,
    this.invalid,
  );

  final Schedule schedule;
  final int occurrences, allDay, cancelled, unsupported, invalid;
  bool get incomplete => unsupported > 0 || invalid > 0;

  static CalendarImport _expand(
    Iterable<_CalendarSeries> events,
    Schedule current,
    Json meta, {
    required DateTime? from,
    required DateTime? through,
    required bool includeAllDay,
    required CalendarSource source,
    required bool deriveTerm,
  }) {
    final calDav = source == CalendarSource.calDav;
    final exchange = source == CalendarSource.exchange;
    final split =
        !deriveTerm &&
        !exchange &&
        current.rules.isNotEmpty &&
        current.termDates == (from, through);
    final meetings = <_Meeting>[];
    var allDay = 0, cancelled = 0, unsupported = 0, invalid = 0;
    final weeks = exchange
        ? meta.integer('X-NEXIO-WEEKS', current.weeks).clamp(1, 100)
        : deriveTerm
        ? 100
        : current.weeks;
    for (final event in events) {
      final fields = event.fields;
      if (fields.str('STATUS').trim().toUpperCase() == 'CANCELLED') {
        cancelled++;
        continue;
      }
      if (!fields.containsKey('DTSTART') ||
          fields.str('SUMMARY').trim().isEmpty) {
        invalid++;
        continue;
      }
      final previous = meetings.length;
      try {
        if (!includeAllDay && event.start.allDay) {
          allDay++;
          continue;
        }
        for (final day in event.occurrences(
          weeks,
          from: from,
          through: through,
        )) {
          // Paused weekdays share a week number with the active half. They
          // must not turn into a class on a different date.
          if (split && current.isPause(day)) continue;
          meetings.add((event: event, day: day, span: event.spanFor(day)));
          if (meetings.length > 30000) break;
        }
      } on FormatException catch (error) {
        if (exchange) rethrow;
        meetings.length = previous;
        if (error is _UnsupportedRecurrence) {
          unsupported++;
        } else {
          invalid++;
        }
      }
      if (meetings.length > 30000) {
        throw const FormatException('日历课程超出学期范围');
      }
    }
    if (meetings.isEmpty) throw const FormatException('没有符合条件的课程');
    final earliest = meetings
        .map((m) => m.day)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final inTerm =
        current.weekAt(earliest) >= 1 &&
        current.weekAt(earliest) <= current.weeks;
    final start = deriveTerm
        ? earliest.monday
        : from ??
              parseDate(meta['X-NEXIO-START']) ??
              (inTerm ? current.start : earliest.monday);
    final result = Schedule(
      start: start,
      name: calDav
          ? 'CalDAV 导入课表'
          : limited(meta.str('X-WR-CALNAME', 'ICS 导入课表'), 80),
      weeks: deriveTerm
          ? 1
          : !split && through != null
          ? (through.daysFrom(start.monday) ~/ 7 + 1).clamp(1, 100)
          : weeks,
      routine: Routine(current.routine.data),
      rules: split ? [...current.rules] : null,
    );
    if (!exchange) {
      if (!split) {
        meetings.removeWhere((m) => m.day.daysFrom(start.monday) >= 700);
      }
      meetings.sort((a, b) => a.day.compareTo(b.day));
    }
    final lessons = <DateTime, List<Lesson>>{};
    final groups = <_CourseKey, _WeekBucket>{};
    final ids = <String>{};
    for (final (:event, :day, :span) in meetings) {
      final week = result.weekAt(day);
      if (week < 1 || week > 100) throw const FormatException('日历课程超出学期范围');
      if (week > result.weeks) result.weeks = week;
      final fields = event.fields;
      final (room, teacher) = CalendarFormat._place(event, legacy: exchange);
      // A time can represent a different section in another season. Match
      // against the day's actual routine before grouping by section.
      final exact =
          event.custom == null &&
          day.second == 0 &&
          event.duration.inSeconds % 60 == 0;
      final sections = exact
          ? ShareFormat.exactSections(
              span,
              lessons.putIfAbsent(day.date, () => result.routine.lessons(day)),
            )
          : null;
      final key = (
        source: calDav ? event.uid : fields.str('X-NEXIO-COURSE'),
        name: limited(fields.str('SUMMARY'), 200),
        room: limited(room, 200),
        teacher: limited(teacher, 150),
        day: day.weekday,
        first: sections?.$1 ?? 0,
        last: sections?.$2 ?? 0,
        start: sections == null ? hm(span.start) : '',
        end: sections == null ? hm(span.end) : '',
      );
      final bucket = groups.putIfAbsent(
        key,
        () => _WeekBucket(
          calDav ? _identifier(key, ids) : newId(),
          calDav
              ? null
              : int.tryParse(fields.str('X-NEXIO-COLOR'))?.toUnsigned(32),
        ),
      );
      bucket.notes[week] = limited(fields.str('DESCRIPTION'));
    }
    result.courses = [
      for (final entry in groups.entries) entry.value.course(entry.key),
    ];
    return CalendarImport._(
      result,
      meetings.length,
      allDay,
      cancelled,
      unsupported,
      invalid,
    );
  }

  static String _identifier(_CourseKey key, Set<String> ids) {
    final hash = fnv1a64(
      [
        key.source,
        key.name,
        key.day,
        key.first,
        key.last,
        key.start,
        key.end,
        key.room,
        key.teacher,
      ].join('|'),
    );
    String hex(int n) => n.toRadixString(16).padLeft(8, '0');
    final base = 'cdav_${hex(hash >>> 32)}${hex(hash & 0xffffffff)}';
    var id = base, suffix = 2;
    while (!ids.add(id)) {
      id = '${base}_${suffix++}';
    }
    return id;
  }
}

typedef _CourseKey = ({
  String source,
  String name,
  int day,
  int first,
  int last,
  String start,
  String end,
  String room,
  String teacher,
});

class _WeekBucket {
  _WeekBucket(this.id, this.color);
  final String id;
  final int? color;
  final notes = <int, String>{};
  Course course(_CourseKey key) {
    final note = notes.values.first;
    final weeks = notes.keys.toList()..sort();
    return Course(
      id: id,
      name: key.name,
      room: key.room,
      teacher: key.teacher,
      day: key.day,
      first: key.first == 0 ? 1 : key.first,
      last: key.last == 0 ? 1 : key.last,
      custom: key.first == 0
          ? Span.parse('${key.start}-${key.end}', overnight: true)
          : null,
      weeks: weeks,
      color: color,
      note: note,
      weekNotes: {
        for (final e in notes.entries)
          if (e.value != note) e.key: e.value,
      },
    );
  }
}
