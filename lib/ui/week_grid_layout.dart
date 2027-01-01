import 'dart:math' as math;
import 'dart:ui';

import '../domain/grid.dart';
import '../domain/schedule.dart';

/// Grid coordinates start below the pinned dates, before scrolling.
/// Card drawing, empty-cell actions and drops all use the same columns.
class WeekGridLayout {
  WeekGridLayout({
    required this.width,
    required this.dates,
    required this.axes,
    required List<List<Occurrence>> entries,
  }) : layers = [
         for (int i = 0; i < axes.length; i++) axes[i].layers(entries[i]),
       ];

  final double width;
  final List<DateTime> dates;
  final List<GridAxis> axes;
  final List<Iterable<Block>> layers;

  static bool isWide(double width) => width >= 600;
  static double railWidth(bool wide) => wide ? 56 : 36;
  static double startInset(bool wide) => wide ? 24 : 0;
  static double endInset(bool wide) => wide ? 24 : 2;
  static double firstColumn(bool wide) => startInset(wide) + railWidth(wide);
  bool get wide => isWide(width);
  double get rail => firstColumn(wide);
  double get cellWidth => (width - rail - endInset(wide)) / dates.length;
  double get letter => wide
      ? 15
      : cellWidth < 39
      ? 12
      : 14;
  double left(int day) => rail + cellWidth * day;
  int _dayAt(double x) => ((x - rail) / cellWidth).floor();

  Rect bounds(int day, Block block) {
    const gap = 4.0;
    return Rect.fromLTWH(
      left(day) + gap / 2,
      block.top + 2,
      math.max(1, cellWidth - gap),
      math.max(9, block.height - 4),
    );
  }

  Block? find(int day, String id) {
    for (final block in layers[day]) {
      if (block.items.any((e) => e.id == id && !e.inactive)) return block;
    }
    return null;
  }

  Rect? sourceOf(String id) {
    for (int day = 0; day < dates.length; day++) {
      final block = find(day, id);
      if (block != null) return bounds(day, block);
    }
    return null;
  }

  Slot? hit(Offset point) {
    if (point.dx < rail || point.dx >= width - endInset(wide)) return null;
    final day = _dayAt(point.dx);
    return axes[day].hit(dates[day], point.dy);
  }

  Rect slotBounds(Slot slot) {
    final day = dates.indexOf(slot.date);
    final column = axes[day];
    return Rect.fromLTRB(
      left(day),
      column.topOf(slot),
      left(day + 1),
      column.bottomOf(slot),
    );
  }

  /// A pointer can straddle the rail or the last column while turning a
  /// page. Only the horizontal position snaps to the nearest day.
  ({Slot slot, Rect bounds})? drop(
    Offset topLeft,
    Size size,
    Occurrence event,
  ) {
    final day = _dayAt(topLeft.dx + size.width / 2).clamp(0, dates.length - 1);
    final column = axes[day];
    final y = topLeft.dy + math.min(column.row, size.height) / 2;
    if (y < 0 || y >= column.height) return null;
    final slot = column.dropCourse(
      dates[day],
      event,
      top: topLeft.dy - 2,
      leadingCenter: y,
    );
    if (slot == null) return null;
    // A timeline preview keeps the source duration, even when the target
    // lessons span a longer break.
    if (!column.timeline && slot.lesson != null) {
      return (slot: slot, bounds: slotBounds(slot));
    }
    final start = slot.range!.start;
    final top = column.position(start);
    final end = column.position(start + event.span.duration);
    return (
      slot: slot,
      bounds: Rect.fromLTWH(left(day), top, cellWidth, math.max(13, end - top)),
    );
  }
}
