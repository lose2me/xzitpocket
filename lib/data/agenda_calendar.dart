import 'dart:convert';
import '../domain/agenda.dart';
import '../domain/messages.dart';
import '../domain/values.dart';

typedef CalendarInput = ({
  List<Agenda> items,
  DateTime today,
  bool harmony,
  Messages messages,
});

/// A separate set of marked calendar events for the user's agendas and exams.
/// Reminders stay with the notification scheduler to prevent duplicate alerts.
class AgendaCalendar {
  static const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  static const _units = ['', 'DAILY', 'WEEKLY', 'MONTHLY', 'MONTHLY', 'YEARLY'];

  static Json _recurrence(AgendaPattern rule) {
    final unit = rule.unit;
    final day = rule.until;
    final until = day?.addDays(1).subtract(const Duration(seconds: 1));
    // RFC 5545 permits just one of UNTIL and COUNT. Older archives may
    // include both. Limit the count to occurrences through the inclusive day.
    final count = day != null && rule.count > 0
        ? rule.through(day).length
        : rule.count;
    final parts = <String>[
      'FREQ=${_units[unit]}',
      'INTERVAL=${rule.interval}',
      if (unit == 2 || unit == 4)
        'BYDAY=${[for (final d in rule.days) "${unit == 4 ? rule.ordinal : ''}${_days[d - 1]}"].join(',')}',
      if (unit == 2) 'WKST=MO',
      if (unit == 3 || unit == 5) 'BYMONTHDAY=${rule.monthDays.join(',')}',
      if (unit == 5) 'BYMONTH=${rule.months.join(',')}',
      if (count > 0)
        'COUNT=$count'
      else if (until != null)
        'UNTIL=${until.toUtc().toIso8601String().substring(0, 19).replaceAll(RegExp('[-:]'), '')}Z',
    ];
    return {
      ...rule.toJson()
        ..remove('until')
        ..remove('count'),
      if (count > 0)
        'count': count
      else if (until != null)
        'expire': until.millisecondsSinceEpoch,
      'rrule': parts.join(';'),
    };
  }

  static bool _expandForHarmony(AgendaPattern rule) =>
      rule.unit == 4 && rule.ordinal < 0 ||
      (rule.unit == 3 || rule.unit == 5) && rule.monthDays.contains(-1);

  static String encode(CalendarInput input) {
    final events = <Json>[];
    final limit = DateTime(2200, 12, 31);
    for (final item in input.items) {
      final rule = item.pattern;
      final first = rule.through(limit).firstOrNull;
      if (first == null || first.year < 1970) {
        throw const FormatException('系统日历不支持该日程的日期范围');
      }
      final id = base64Url.encode(utf8.encode(item.id)).replaceAll('=', '');
      final description = [
        if (item.seat?.trim().isNotEmpty == true)
          input.messages.fmt('座位 %s', [item.seat!]),
        if (item.note.isNotEmpty) item.note,
      ].join('\n');
      void add(DateTime date, {bool repeat = false}) {
        if (events.length >= 30000) throw const FormatException('日程过多，无法一次同步');
        final start = date.at(item.span.start).millisecondsSinceEpoch;
        final end = date.at(item.span.end).millisecondsSinceEpoch;
        if (end <= start) throw const FormatException('系统日历不支持该日程的日期范围');
        events.add({
          'uid': '$id-${date.iso}',
          'title': item.title,
          'location': item.room,
          'description': description,
          'begin': start,
          'end': end,
          if (repeat) 'rule': _recurrence(rule),
        });
      }

      if (input.harmony && _expandForHarmony(rule)) {
        // CalendarKit has no negative BYDAY or BYMONTHDAY. Finite series are
        // exported in full. For open-ended rules retain the surrounding years.
        final open = rule.count == 0 && rule.until == null;
        final end = open ? DateTime(input.today.year + 3, 1, 0) : limit;
        final from = DateTime(input.today.year - 1);
        for (final date in rule.through(end)) {
          if (!open || !date.isBefore(from)) add(date);
        }
        if (open && first.isAfter(end)) add(first);
      } else {
        add(first, repeat: rule.repeating);
      }
    }
    final text = jsonEncode({
      'kind': 'agenda',
      'events': events,
      'alarm': null,
    });
    if (utf8.encode(text).length > 8 * 1024 * 1024) {
      throw const FormatException('日程过多，无法一次同步');
    }
    return text;
  }
}
