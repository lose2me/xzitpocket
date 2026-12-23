import 'values.dart';

/// Widgets point to a relative day. A notification is about a specific
/// occurrence, even if the user opens it after midnight or on another week.
class ScheduleTarget {
  const ScheduleTarget(this.date, {this.week = false});
  final DateTime date;
  final bool week;

  String get route => '${week ? 'week' : 'day'}/${date.iso}';
  static final _route = RegExp(r'^(day|week)/(\d{4}-\d{2}-\d{2})$');

  static ScheduleTarget? parse(Object? raw, DateTime today) {
    if (raw == 'today' || raw == 'week') {
      return ScheduleTarget(today.date, week: raw == 'week');
    }
    if (raw == 'tomorrow') return ScheduleTarget(today.date.addDays(1));
    if (raw is! String) return null;
    final match = _route.firstMatch(raw);
    final date = parseDate(match?[2]);
    return date == null
        ? null
        : ScheduleTarget(date, week: match![1] == 'week');
  }
}
