import 'dart:collection';
import 'dart:math' as math;

/// Half-open ranges work for both clock times and one-based class sections.
/// Each connected group gets its own column count. Longer items lead on ties.
typedef Interval<T> = ({T item, int start, int end});
typedef Lane<T> = ({T item, int start, int end, int index, int count});

List<Lane<T>> partition<T>(Iterable<Interval<T>> intervals, {int minimum = 0}) {
  final sorted = intervals.where((e) => e.start < e.end).indexed.toList()
    ..sort((a, b) {
      final start = a.$2.start.compareTo(b.$2.start);
      if (start != 0) return start;
      final end = b.$2.end.compareTo(a.$2.end);
      return end == 0 ? a.$1.compareTo(b.$1) : end;
    });
  final result = <Lane<T>>[];
  final group = <(Interval<T>, int)>[];
  final active = SplayTreeMap<int, List<int>>();
  final free = SplayTreeSet<int>();
  int width = 0;
  void flush() {
    for (final (e, col) in group) {
      result.add((
        item: e.item,
        start: e.start,
        end: e.end,
        index: col,
        count: width,
      ));
    }
    group.clear();
    free.clear();
    width = 0;
  }

  for (final (_, interval) in sorted) {
    while (active.isNotEmpty && active.firstKey()! <= interval.start) {
      free.addAll(active.remove(active.firstKey())!);
    }
    if (active.isEmpty && group.isNotEmpty) flush();
    final col = free.isEmpty ? width++ : free.first;
    free.remove(col);
    final end = math.max(interval.end, interval.start + minimum);
    (active[end] ??= []).add(col);
    group.add((interval, col));
  }
  flush();
  return result;
}
