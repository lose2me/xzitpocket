import 'dart:math' as math;

import 'routine.dart';
import 'schedule.dart';
import 'special.dart';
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

typedef _Interval = ({String label, bool divider, Span? span});

class SectionLayout {
  SectionLayout.timeline(this.height, this.row);

  SectionLayout(
    List<List<Lesson>> days,
    List<List<Occurrence>> entries, {
    required double row,
    double? availableHeight,
    required bool dividers,
    required List<Json> special,
  }) {
    final lessons = days.first;
    if (lessons.isEmpty) throw const FormatException('课表至少要有一节课');
    final minutes = lessons.first.span.duration;
    final activities = [
      for (final block in special)
        if (block.blockTime case final span?) (span: span, block: block),
    ]..sort((a, b) => a.span.start.compareTo(b.span.start));
    // Measure occupied intervals just once, for the whole week. A lunch
    // event replaces its divider, while a special activity adds its own row.
    _Interval interval(int i) {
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
      return (
        label: label,
        divider: rest && dividers,
        span: _occupiedGap(days, entries, i, label.isEmpty),
      );
    }

    const dividerHeight = 24.0;
    double timeHeight(Span span, double size, {bool short = false}) =>
        math.max(short ? 22.0 : 32.0, span.duration * size / minutes);

    List<_Interval>? intervals;
    if (availableHeight != null) {
      intervals = List.generate(lessons.length + 1, interval);
      const minRow = 48.0;
      var space = availableHeight;
      var required = minRow * lessons.length;
      for (final gap in intervals) {
        if (gap.span case final span?) {
          required += timeHeight(span, minRow, short: gap.label.isEmpty);
        } else if (gap.divider) {
          space -= dividerHeight;
        }
      }
      for (final item in activities) {
        required += timeHeight(item.span, minRow);
      }
      row = (minRow * space / required).clamp(minRow, 92.0);
    }
    this.row = row;
    int next = 0;
    double y = 0;
    for (int i = 0; i <= lessons.length; i++) {
      final after = i == lessons.length;
      final (:label, :divider, :span) = intervals?[i] ?? interval(i);
      if (span != null) {
        final h = timeHeight(span, row, short: label.isEmpty);
        gaps[i] = TimeRow(span, y, h, label);
        y += h;
      } else if (divider) {
        separators.add((top: y + 2, name: label));
        y += dividerHeight;
      }
      while (next < activities.length &&
          (after || activities[next].span.start < lessons[i].span.end)) {
        final activity = activities[next++];
        final h = timeHeight(activity.span, row);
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

  late final double height, row;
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
