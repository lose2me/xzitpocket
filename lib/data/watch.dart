import 'dart:convert';
import 'dart:typed_data';
import '../domain/course.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';

/// Nexio watch protocol v4.1. Only course data is exported, never notes,
/// personal agenda, stored service settings, or the raw source backup.
class WatchPacket {
  const WatchPacket(this.bytes, this.omitted);
  static const budget = 48 * 1024;
  final Uint8List bytes;
  final int omitted;

  static WatchPacket build((Schedule, DateTime, int) input) {
    final (s, now, before) = input;
    final today = now.date;
    // The v4.0 fallback has just one clock for all seven weekdays.
    // A Tuesday-specific start must never become the base for Monday.
    final lessons = s.routine.lessons(today, 0);
    final first = (s.start.isBefore(today) ? s.start : today).addDays(-60);
    final semesterEnd = s.dateOf(s.weeks, 7);
    final last = (semesterEnd.isAfter(today) ? semesterEnd : today).addDays(60);
    final holidays = _holidays(s, first, last);
    final dates = <DateTime>{today};
    for (final h in holidays) {
      if (h.workday) {
        for (int i = 0; i <= h.end.daysFrom(h.start) && i < 31; i++) {
          dates.add(h.start.addDays(i));
        }
      } else {
        dates.addAll([h.start.addDays(-1), h.start, h.end, h.end.addDays(1)]);
      }
    }
    _addScheduleExceptions(s, lessons, dates);
    final candidates =
        dates.where((d) => !d.isBefore(first) && !d.isAfter(last)).toList()
          ..sort((a, b) {
            final pastA = a.isBefore(today), pastB = b.isBefore(today);
            if (pastA != pastB) return pastA ? 1 : -1;
            return pastA ? b.compareTo(a) : a.compareTo(b);
          });
    final counts = s.routine.counts;
    final overrides = <Json>[];
    final payload = {
      'protocol': 'nexio.schedule',
      'action': 'replace',
      'version': 4.1,
      'schedule_name': s.name,
      'sentAt': now.millisecondsSinceEpoch,
      'settings': {
        'class_start_time': s.start.iso.replaceAll('-', '/'),
        'current_week': s.weekAt(today),
        'total_weeks': s.weeks,
        for (int i = 0; i < 3; i++) '${periodKeys[i]}_sections': counts[i],
        'pre_class_reminder_minutes': before.clamp(0, 180),
      },
      'times': {
        for (int i = 0; i < 3; i++)
          periodKeys[i]: {
            for (final lesson in lessons)
              if (lesson.period == i)
                '${lesson.relative}': lesson.span.toString(),
          },
      },
      'courses': [for (final c in s.courses) _course(c)],
      'holidays': [
        for (final h in holidays)
          {
            'date': h.start.iso,
            'endDate': h.end == h.start ? '' : h.end.iso,
            'name': h.name,
            'type': h.workday ? 1 : 0,
            'custom': h.custom,
            'followDate': h.follow?.iso ?? '',
          },
      ],
      'overrides': overrides,
    };
    int remaining = budget - utf8.encode(jsonEncode(payload)).length;
    for (final d in candidates) {
      if (remaining <= 0 || overrides.length == 90) break;
      final entry = _override(s, d, lessons);
      final length =
          utf8.encode(jsonEncode(entry)).length + (overrides.isEmpty ? 0 : 1);
      if (length > remaining) continue;
      remaining -= length;
      overrides.add(entry);
    }
    overrides.sort((a, b) => a.str('date').compareTo(b.str('date')));
    return WatchPacket(
      utf8.encode(jsonEncode(payload)),
      candidates.length - overrides.length,
    );
  }

  /// The watch cannot infer split teaching weeks or seasonal/weekday
  /// clocks from its flat table. Only override dates with affected courses.
  static void _addScheduleExceptions(
    Schedule s,
    List<Lesson> base,
    Set<DateTime> dates,
  ) {
    final rules = s.rules.isNotEmpty;
    if (!rules &&
        s.routine.seasons.length < 2 &&
        object(s.routine.forDate(s.start)['weekdayTimes']).isEmpty) {
      return;
    }
    final times = <DateTime, List<Lesson>>{};
    final start = s.start.monday;
    for (final c in s.courses) {
      if (!rules && c.custom != null) continue;
      final usual = c.range(base);
      for (final week in c.weeks) {
        if (week < 1 || week > s.weeks) continue;
        final actual = s.dateOf(week, c.day);
        if (rules) {
          final flat = start.addDays((week - 1) * 7 + c.day - 1);
          if (flat != actual) {
            // Cancel stale entries as well as adding their new dates.
            dates.addAll([flat, actual]);
            continue;
          }
        }
        if (dates.contains(actual) || c.custom != null) continue;
        final current = c.range(
          times.putIfAbsent(actual, () => s.routine.lessons(actual)),
        );
        if (current?.start != usual?.start || current?.end != usual?.end) {
          dates.add(actual);
        }
      }
    }
  }

  static List<Holiday> _holidays(Schedule s, DateTime first, DateTime last) {
    if (!s.options.flag('holidays', true)) return [];
    final all = s.holidays.reversed.where(
      (h) => !h.start.isAfter(last) && !h.end.isBefore(first),
    );
    final result = <Holiday>[];
    for (final h in [
      ...all.where((h) => h.custom),
      ...all.where((h) => !h.custom),
    ]) {
      if (!result.any((e) => e.covers(h.start) && e.covers(h.end))) {
        result.add(h);
      }
    }
    return result;
  }

  static Json _override(Schedule schedule, DateTime date, List<Lesson> base) {
    final h = schedule.holidayOn(date);
    final display = h?.follow ?? date;
    final courses = <Json>[];
    for (final event in schedule.on(date)) {
      final c = event.course;
      if (c == null) continue;
      final usual = c.range(base);
      final diff =
          usual?.start != event.span.start || usual?.end != event.span.end;
      courses.add(_course(c, forced: diff ? event.span : null));
    }
    return {
      'date': date.iso,
      'weekday': display.weekday,
      'week': schedule.weekAt(display),
      'holiday': h != null && !h.workday,
      'workswap': h?.workday ?? false,
      'holidayName': h?.name ?? '',
      'courses': courses,
    };
  }

  static Json _course(Course c, {Span? forced}) {
    final weeks = c.weeks.toList()..sort();
    final time = forced ?? c.custom;
    return {
      'id': c.id,
      'name': c.name,
      'dayOfWeek': c.day,
      'startSection': c.first,
      'endSection': c.last,
      'startWeek': weeks.first,
      'endWeek': weeks.last,
      'weekType': 0,
      'selectedWeeks': weeks,
      'isCustomTime': time != null,
      'customStartTime': time == null ? '' : hm(time.start),
      'customEndTime': time == null ? '' : hm(time.end),
      'location': c.room,
      'teacher': c.teacher,
    };
  }
}
