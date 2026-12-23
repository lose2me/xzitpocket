import 'dart:math' as math;

import 'routine.dart';
import 'schedule.dart';
import 'values.dart';

/// A non-numbered row in the week grid. A special activity occupies its own
/// band, while a timed break is part of the minute-to-position scale.
class TimeRow {
  const TimeRow(this.span, this.top, this.height, this.label);
  final Span span;
  final double top, height;
  final String label;
  double get bottom => top + height;
}

class SectionLayout {
  SectionLayout.timeline(this.height);

  SectionLayout(
    List<List<Lesson>> days,
    List<List<Occurrence>> entries, {
    required double row,
    required bool dividers,
    required List<Json> special,
  }) {
    final lessons = days.first;
    if (lessons.isEmpty) throw const FormatException('课表至少要有一节课');
    final rate = row / lessons.first.span.duration;
    final activities = [
      for (final block in special)
        if (Span.parse("${block.str('startTime')}-${block.str('endTime')}")
            case final span?)
          (span: span, block: block),
    ]..sort((a, b) => a.span.start.compareTo(b.span.start));
    int next = 0;
    double y = 0;
    for (int i = 0; i <= lessons.length; i++) {
      final before = i == 0;
      final after = i == lessons.length;
      final rest =
          !before && !after && lessons[i - 1].period != lessons[i].period;
      final label = before
          ? '-'
          : after
          ? '+'
          : rest
          ? (lessons[i].period == 1 ? '午休' : '晚休')
          : '';
      final span = _occupiedGap(days, entries, i, label.isEmpty);
      if (span != null) {
        final h = math.max(label.isEmpty ? 22.0 : 32.0, span.duration * rate);
        gaps[i] = TimeRow(span, y, h, label);
        y += h;
      } else if (rest && dividers) {
        separators.add((top: y + 2, name: label));
        y += 24;
      }
      while (next < activities.length &&
          (after || activities[next].span.start < lessons[i].span.end)) {
        final activity = activities[next++];
        final h = math.max(32.0, activity.span.duration * rate);
        bands.add((
          row: TimeRow(activity.span, y, h, ''),
          block: activity.block,
        ));
        y += h;
      }
      if (!after) {
        tops.add(y);
        y += row;
      }
    }
    height = y;
  }

  late final double height;
  final tops = <double>[];
  final separators = <({double top, String name})>[];
  final gaps = <int, TimeRow>{};
  final bands = <({TimeRow row, Json block})>[];

  // The visible extent is shared by all columns, even if only one day has
  // an event in the break. Intersect with each day's own lesson times.
  static Span? _occupiedGap(
    List<List<Lesson>> days,
    List<List<Occurrence>> entries,
    int i,
    bool short,
  ) {
    int lo = 1440, hi = 0;
    for (int d = 0; d < days.length; d++) {
      final lessons = days[d];
      final a = i == 0 ? 0 : lessons[i - 1].span.end;
      final b = i == lessons.length ? 1440 : lessons[i].span.start;
      if (a >= b) continue;
      for (final event in entries[d]) {
        final span = event.span;
        if (span.end <= a || span.start >= b) continue;
        // Section courses run across short breaks without inserting rows.
        if (short && span.start < a && span.end > b) continue;
        final start = i == lessons.length ? a : math.max(a, span.start);
        final end = i == 0 ? b : math.min(b, span.end);
        lo = math.min(lo, start);
        hi = math.max(hi, end);
      }
    }
    return hi > lo ? Span(lo, hi) : null;
  }
}
