import 'plans.dart';
import 'routine.dart';
import 'values.dart';

Set<int> blockDays(Json item) => {
  for (
    int day = item.integer('startDay', 1).clamp(1, 7);
    day <= item.integer('endDay', 7).clamp(1, 7);
    day++
  )
    day,
};

/// Backups store consecutive weekday ranges. Disjoint selections need separate
/// items so that editing one of them never occupies the days in between.
List<Json> arrangeDays(
  List<Json> items,
  Json? editing,
  String name,
  Set<int> days,
) {
  final result = [
    for (final item in items)
      if (item != editing) item,
  ];
  final ordered = days.toList()..sort();
  final id = DateTime.now().microsecondsSinceEpoch;
  for (int i = 0; i < ordered.length; i++) {
    final start = ordered[i];
    while (i + 1 < ordered.length && ordered[i + 1] == ordered[i] + 1) {
      i++;
    }
    result.add({
      'id': id + i,
      'name': name,
      'startDay': start,
      'endDay': ordered[i],
    });
  }
  return result
    ..sort((a, b) => a.integer('startDay').compareTo(b.integer('startDay')));
}

extension ActivityPlan on Routine {
  Routine withBlocks(DateTime date, List<Json> blocks) {
    if (seasons.isEmpty) return Routine({...data, 'specialBlocks': blocks});
    final active = forDate(date);
    final all = plans;
    final plan = all.firstWhere(
      (p) =>
          p.integer('effectiveMonth', 1) ==
              active.integer('effectiveMonth', 1) &&
          p.integer('effectiveDay', 1) == active.integer('effectiveDay', 1),
    );
    plan['specialBlocks'] = blocks;
    return withPlans(all);
  }
}
