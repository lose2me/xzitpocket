import 'recurrence.dart';
import 'schedule_json.dart';
import 'values.dart';

class Agenda {
  static const maxReminderDays = 30;

  Agenda({
    String? id,
    required this.title,
    required this.date,
    required this.span,
    this.room = '',
    this.note = '',
    this.color = 0,
    this.repeat = const {},
    this.seat,
    this.reminder,
  }) : id = id == null || id.isEmpty ? newId() : id;
  final String id, title, room, note;
  final String? seat;
  final DateTime date;
  final Span span;
  final int color;
  final Json repeat;
  final int? reminder;
  bool get exam => seat != null;

  Agenda withNote(String value) => Agenda(
    id: id,
    title: title,
    date: date,
    span: span,
    room: room,
    note: value,
    color: color,
    repeat: repeat,
    seat: seat,
    reminder: reminder,
  );

  factory Agenda.fromJson(Json j) {
    final date = parseDate(j['date']);
    final time = Span.fromClocks(
      j.str('startTime'),
      j.str('endTime'),
      overnight: j['exam'] == null,
    );
    if (date == null || time == null || j.str('title').trim().isEmpty) {
      throw const FormatException('日程数据不完整');
    }
    return Agenda(
      id: j.str('id'),
      title: limited(j.str('title')),
      date: date,
      span: time,
      room: limited(j.str('location'), 30),
      note: j.str('note'),
      color: j.integer('color'),
      repeat: ScheduleJson.repeat(object(j['repeat'])),
      seat: j['exam'] == null ? null : object(j['exam']).str('seat'),
      reminder: j['reminderMinutes'] == null
          ? null
          : j.integer('reminderMinutes'),
    );
  }
  Json toJson() => {
    'id': id,
    'title': title,
    'date': date.iso,
    'startTime': hm(span.start),
    'endTime': hm(span.end),
    'location': room,
    'color': color,
    'note': note,
    if (reminder != null) 'reminderMinutes': reminder,
    if (repeat.isNotEmpty) 'repeat': ScheduleJson.repeat(repeat),
    if (exam) 'exam': {'seat': seat},
  };

  late final pattern = AgendaPattern(date, exam ? const {} : repeat);
  bool occursOn(DateTime day) =>
      repeat.isEmpty || exam ? day.sameDate(date) : pattern.matches(day);
}

/// Calendar export and in-app scheduling share the same local anchor,
/// weekday numbering, and inclusive end date.
class AgendaPattern {
  AgendaPattern(this.anchor, Json raw)
    : unit = raw.integer('unit'),
      interval = raw.integer('interval', 1).clamp(1, 99),
      until = parseDate(raw['until']),
      count = raw.integer('count').clamp(0, 99),
      days = _selected(raw['days'], 7, anchor.weekday),
      months = _selected(raw['months'], 12, anchor.month),
      monthDays = _selected(raw['monthDays'], 31, anchor.day, last: true),
      ordinal = _ordinal(raw.integer('ordinal', 1));

  final DateTime anchor;
  final DateTime? until;
  final int unit, interval, count, ordinal;
  final List<int> days, months, monthDays;
  bool get repeating => unit >= 1 && unit <= 5;
  static int _ordinal(int n) => n == -1 || n >= 1 && n <= 5 ? n : 1;
  static List<int> _selected(
    Object? raw,
    int max,
    int fallback, {
    bool last = false,
  }) {
    final result =
        numbers(
            raw,
          ).where((n) => n >= 1 && n <= max || last && n == -1).toSet().toList()
          ..sort();
    return result.isEmpty ? [fallback] : result;
  }

  Json toJson() => !repeating
      ? {}
      : {
          'unit': unit,
          'interval': interval,
          if (unit == 2 || unit == 4) 'days': days,
          if (unit == 3 || unit == 5) 'monthDays': monthDays,
          if (unit == 4) 'ordinal': ordinal,
          if (unit == 5) 'months': months,
          if (until != null) 'until': until!.iso,
          if (count > 0) 'count': count,
        };
  late final _short = RepeatDays(
    first: anchor,
    interval: interval,
    weekly: unit == 2,
    weekdays: unit == 1 ? const [] : days,
  );
  late final _long = RepeatMonths(anchor, toJson());

  bool matches(DateTime day) {
    if (until != null && day.daysFrom(until!) > 0) return false;
    if (!repeating) return day.sameDate(anchor);
    if (unit <= 2) {
      return _short.matches(day) && (count == 0 || _short.before(day) < count);
    }
    return _long.matches(day.date, count);
  }

  Iterable<DateTime> through(DateTime end) sync* {
    if (until != null && until!.isBefore(end)) end = until!;
    if (anchor.isAfter(end)) return;
    if (!repeating) {
      yield anchor;
      return;
    }
    if (unit >= 3) {
      final selected = _long.through(end);
      yield* count == 0 ? selected : selected.take(count);
      return;
    }
    int seen = 0;
    if (unit == 1) {
      for (var d = anchor; !d.isAfter(end); d = d.addDays(interval)) {
        yield d;
        if (++seen == count) return;
      }
    } else {
      for (
        var monday = anchor.monday;
        !monday.isAfter(end);
        monday = monday.addDays(interval * 7)
      ) {
        for (final day in days) {
          final d = monday.addDays(day - 1);
          if (d.isBefore(anchor)) continue;
          if (d.isAfter(end)) return;
          yield d;
          if (++seen == count) return;
        }
      }
    }
  }
}
