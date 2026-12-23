import 'dart:math' as math;
import 'schedule.dart';
import 'values.dart';

extension TeachingWeeks on Schedule {
  DateTime originalDate(int week, int day) =>
      start.monday.addDays((week - 1) * 7 + day - 1);

  int teachingWeek(WeekRule rule) => weekAt(originalDate(rule.first, 1));

  int get lastYear => dateOf(weeks, 7).year;
}

/// Edits use calendar weeks. The saved timetable is indexed by teaching weeks,
/// which omit the pause between the two selected parts.
class WeekReorganization {
  WeekReorganization(this.term, [this.previous])
    : others = [
        for (final r in term.rules)
          if (r != previous) r,
      ];

  final Schedule term;
  final WeekRule? previous;
  final List<WeekRule> others;

  int get lastWeek {
    final expanded = others.fold(
      term.weeks + 1,
      (n, r) => n + r.second - r.first,
    );
    return math
        .max(expanded, term.rules.lastOrNull?.second ?? 0)
        .clamp(1, WeekRule.maxWeek);
  }

  WeekRule? initial() {
    if (previous != null) return previous;
    const preferred = WeekRule(4, 5, 3);
    if (error(preferred) == null) return preferred;
    int cursor = 1;
    for (final r in others) {
      if (cursor + 1 < r.first) break;
      cursor = r.second + 1;
    }
    final candidate = WeekRule(cursor, cursor + 1, 3);
    return error(candidate) == null ? candidate : null;
  }

  List<WeekRule> withRule(WeekRule rule) =>
      [...others, rule]..sort((a, b) => a.first.compareTo(b.first));

  int weekOf(WeekRule rule) =>
      rule.first -
      others
          .where((r) => r.second < rule.first)
          .fold(0, (n, r) => n + r.second - r.first);

  String? error(WeekRule changed) {
    if (changed.second <= changed.first) return '后半周应晚于前半周';
    if (changed.second > WeekRule.maxWeek) return '重组规则超出本学期';
    if (others.any(
      (r) => r.first <= changed.second && changed.first <= r.second,
    )) {
      return '与已有重组规则重叠';
    }

    // A shorter term can leave another rule outside the semester. It must
    // remain possible to repair one such rule without deleting the others.
    int offset = 0;
    for (final r in withRule(changed)) {
      if (r.first - offset > term.weeks &&
          (r == changed || term.teachingWeek(r) <= term.weeks)) {
        return '重组规则超出本学期';
      }
      offset += r.second - r.first;
    }
    return null;
  }
}
