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

Span? specialTime(String start, String end) {
  final a = parseHm(start), b = parseHm(end);
  if (a == null || b == null || a == b) return null;
  return Span(a, b < a ? b + 1440 : b);
}

extension SpecialBlock on Json {
  Span? get blockTime => specialTime(str('startTime'), str('endTime'));
  String get blockTitle => str('name').trim().isEmpty ? '特殊课程' : str('name');

  Set<int> get activeDays {
    final items = objects(this['items']);
    return items.isEmpty
        ? {1, 2, 3, 4, 5, 6, 7}
        : items.expand(blockDays).toSet();
  }
}

Iterable<(int, int)> weekdayRanges(Set<int> days) sync* {
  final ordered = days.toList()..sort();
  for (int i = 0; i < ordered.length; i++) {
    final start = ordered[i];
    while (i + 1 < ordered.length && ordered[i + 1] == ordered[i] + 1) {
      i++;
    }
    yield (start, ordered[i]);
  }
}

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
  var id = DateTime.now().microsecondsSinceEpoch;
  for (final (start, end) in weekdayRanges(days)) {
    result.add({'id': id++, 'name': name, 'startDay': start, 'endDay': end});
  }
  return result
    ..sort((a, b) => a.integer('startDay').compareTo(b.integer('startDay')));
}

typedef SpecialOverlap = ({
  Lesson? lesson,
  String? otherBlock,
  String block,
  int? weekday,
});

// Sunday night and Monday morning belong to consecutive days too.
bool _overlaps(Span a, Set<int> daysA, Span b, Set<int> daysB) =>
    a.intersects(b) && daysA.any(daysB.contains) ||
    a.end > 1440 + b.start && daysA.any((d) => daysB.contains(d % 7 + 1)) ||
    b.end > 1440 + a.start && daysB.any((d) => daysA.contains(d % 7 + 1));

extension ActivityPlan on Routine {
  Span get suggestedBlock {
    final first = lessons().firstOrNull?.span.start ?? 480;
    final start = (first - 40).clamp(0, 1399);
    return Span(start, start + 40);
  }

  /// Warnings belong to the edited plan. They never invalidate a backup.
  Iterable<SpecialOverlap> specialOverlaps() sync* {
    final blocks = [
      for (final item in Routine.sortedBlocks(data))
        if (item.blockTime case final span?)
          (name: item.blockTitle, span: span, days: item.activeDays),
    ];
    if (blocks.isEmpty) return;
    final changed = customDays;
    final regular = {1, 2, 3, 4, 5, 6, 7}..removeAll(changed);
    for (final day in <int?>[if (regular.isNotEmpty) null, ...changed]) {
      final weekdays = day == null ? regular : {day};
      for (final lesson in lessons(null, day)) {
        for (final b in blocks) {
          if (_overlaps(lesson.span, weekdays, b.span, b.days)) {
            yield (
              lesson: lesson,
              otherBlock: null,
              block: b.name,
              weekday: day,
            );
          }
        }
      }
    }
    for (var i = 0; i < blocks.length; i++) {
      final a = blocks[i];
      for (final b in blocks.skip(i + 1)) {
        if (_overlaps(a.span, a.days, b.span, b.days)) {
          yield (
            lesson: null,
            otherBlock: a.name,
            block: b.name,
            weekday: null,
          );
        }
      }
    }
  }

  Routine withBlocks(DateTime date, List<Json> blocks) {
    if (seasons.isEmpty) return Routine({...data, 'specialBlocks': blocks});
    final active = forDate(date);
    final all = plans;
    final plan = all.firstWhere((p) => samePlanDate(p, active));
    plan['specialBlocks'] = blocks;
    return withPlans(all);
  }
}
