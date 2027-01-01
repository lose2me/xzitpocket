import 'dart:math' as math;
import 'routine.dart';
import 'schedule.dart';
import 'section_layout.dart';
import 'values.dart';

class Slot {
  const Slot(this.date, {this.lesson, this.lastLesson, this.span});
  // The add button creates a blank entry on this date. It carries both
  // lesson indices, unlike the separate action for copying an event.
  factory Slot.fromDetails(Occurrence event, Schedule schedule) {
    final lessons = schedule.lessonsOn(event.date);
    if (lessons.isEmpty) return Slot(event.date);
    final first = (event.course?.first ?? 1).clamp(1, lessons.length);
    final last = (event.course?.last ?? 2).clamp(first, lessons.length);
    return Slot(
      event.date,
      lesson: lessons[first - 1],
      lastLesson: lessons[last - 1],
    );
  }
  final DateTime date;
  final Lesson? lesson, lastLesson;
  final Span? span;
  int? get last => lastLesson?.index ?? lesson?.index;
  Span? get range {
    if (span != null || lesson == null) return span;
    return Span(lesson!.span.start, (lastLesson ?? lesson)!.span.end);
  }

  // The routines are ordered. Within a break, use the following lesson.
  static Lesson? lessonAt(List<Lesson> lessons, int minute) =>
      lessons.where((l) => minute <= l.span.end).firstOrNull ??
      lessons.lastOrNull;
  @override
  bool operator ==(Object other) =>
      other is Slot &&
      other.date == date &&
      other.lesson?.index == lesson?.index &&
      other.last == last &&
      other.span?.start == span?.start &&
      other.span?.end == span?.end;
  @override
  int get hashCode =>
      Object.hash(date, lesson?.index, last, span?.start, span?.end);
}

/// Both expanded views follow the visible grid layers, even when the user
/// taps an exposed corner of a card further back.
class CardGroup {
  CardGroup(List<Occurrence> events)
    : ordered = events.toList()..sort(frontFirst) {
    final current = <Occurrence>{};
    for (var i = 0; i < ordered.length; i++) {
      final a = ordered[i];
      for (var j = i + 1; j < ordered.length; j++) {
        final b = ordered[j];
        if (!a.span.intersects(b.span)) continue;
        if (!a.inactive && !b.inactive && !a.cancelled && !b.cancelled) {
          current
            ..add(a)
            ..add(b);
        }
        // An agenda entry belongs to its date. An inactive lesson can
        // still have a conflict in another week of the same term.
        final aWeeks = a.course?.weeks;
        final bWeeks = b.course?.weeks;
        final collide = aWeeks == null
            ? bWeeks?.contains(a.week) ?? a.date == b.date
            : bWeeks == null
            ? aWeeks.contains(b.week)
            : aWeeks.any(bWeeks.contains);
        if (collide) {
          semesterConflicts
            ..add(a)
            ..add(b);
        }
      }
    }
    thisWeek = ordered.where(current.contains).toList();
  }

  final List<Occurrence> ordered;
  final semesterConflicts = <Occurrence>{};
  late final List<Occurrence> thisWeek;

  static int frontFirst(Occurrence a, Occurrence b) {
    final mutedA = a.inactive || a.cancelled;
    final mutedB = b.inactive || b.cancelled;
    if (mutedA != mutedB) return mutedA ? 1 : -1;
    final start = a.span.start.compareTo(b.span.start);
    if (start != 0) return start;
    final end = a.span.end.compareTo(b.span.end);
    return end != 0 ? end : b.id.compareTo(a.id);
  }
}

class Block {
  Block.single(Occurrence item, double top, double bottom)
    : this._([item], top, bottom);
  Block._(this.items, this.top, this.bottom);
  final List<Occurrence> items;
  final double top, bottom;
  bool get muted => first.inactive || first.cancelled;
  double _covered = 0;
  double get visibleHeight => height - _covered;
  bool _hasHidden = false;
  List<Occurrence>? _chain;
  bool get alternatives => _hasHidden || (items.length > 1 && activeCount == 0);

  // A tap must also expose partly covered cards. Only the records with
  // identical endpoints contribute to the badge and size of this card.
  List<Occurrence> get details {
    final selected = first;
    return [
      selected,
      for (final e in _chain ?? items)
        if (e != selected) e,
    ];
  }

  // GridAxis orders a time slot once, with current lessons at the front.
  Occurrence get first => items.first;
  late final int activeCount = items.length == 1
      ? (muted ? 0 : 1)
      : items.where((e) => !e.inactive && !e.cancelled).length;
  double get height => bottom - top;
}

/// Each column projects wall-clock time onto one shared week layout.
class GridAxis {
  factory GridAxis(
    List<Lesson> lessons,
    List<Occurrence> entries, {
    double row = 54,
    bool timeline = false,
    double hour = 72,
    bool realDuration = true,
    bool dividers = true,
  }) => week(
    [lessons],
    [entries],
    row: row,
    timeline: timeline,
    hour: hour,
    realDuration: realDuration,
    dividers: dividers,
  ).single;

  GridAxis._(
    this.lessons,
    this.layout,
    this.timeline,
    this.hour,
    this.realDuration,
  );

  final List<Lesson> lessons;
  final SectionLayout layout;
  final double hour;
  double get row => layout.row;
  final bool timeline, realDuration;
  double get height => layout.height;
  List<double> get tops => layout.tops;
  List<({double top, String name})> get separators => layout.separators;

  static List<GridAxis> week(
    List<List<Lesson>> days,
    List<List<Occurrence>> entries, {
    double row = 54,
    bool timeline = false,
    double hour = 72,
    bool realDuration = true,
    bool dividers = true,
    List<Json> special = const [],
    double? availableHeight,
  }) {
    assert(days.isNotEmpty && days.length == entries.length);
    final layout = timeline
        ? SectionLayout.timeline(24 * hour, row)
        : SectionLayout(
            days,
            entries,
            row: row,
            availableHeight: availableHeight,
            dividers: dividers,
            special: special,
          );
    return [
      for (final day in days)
        GridAxis._(day, layout, timeline, hour, realDuration),
    ];
  }

  (int, int) _gapBounds(int i, TimeRow gap) {
    final a = i == 0 ? 0 : lessons[i - 1].span.end;
    final b = i == lessons.length ? 1440 : lessons[i].span.start;
    final start = math.max(a, gap.span.start);
    final end = math.min(b, gap.span.end);
    return start < end ? (start, end) : (a, b);
  }

  double position(int minute) {
    if (timeline) return minute * hour / 60;
    for (int i = 0; i <= lessons.length; i++) {
      if (i == lessons.length || minute < lessons[i].span.start) {
        final gap = layout.gaps[i];
        if (gap != null) {
          final (start, end) = _gapBounds(i, gap);
          return gap.top +
              gap.height * (minute.clamp(start, end) - start) / (end - start);
        }
        if (i == 0) return 0;
        final bottom = tops[i - 1] + row;
        if (i == lessons.length) return bottom;
        final start = lessons[i - 1].span.end;
        return bottom +
            (minute - start) *
                (tops[i] - bottom) /
                (lessons[i].span.start - start);
      }
      final span = lessons[i].span;
      if (minute <= span.end) {
        return tops[i] + (minute - span.start) * row / span.duration;
      }
    }
    return height;
  }

  /// Map the visible edge to the same fraction of a lesson or break after
  /// the row height changes. Fixed dividers do not scale with the lessons.
  double reflowOffset(GridAxis previous, double offset) {
    double oldEnd = 0, newEnd = 0;
    for (var i = 0; i < math.min(previous.tops.length, tops.length); i++) {
      final oldTop = previous.tops[i], newTop = tops[i];
      if (offset < oldTop) {
        final t = (offset - oldEnd) / (oldTop - oldEnd);
        return newEnd + t * (newTop - newEnd);
      }
      oldEnd = oldTop + previous.row;
      newEnd = newTop + row;
      if (offset <= oldEnd) {
        return newTop + (offset - oldTop) * row / previous.row;
      }
    }
    return newEnd + offset - oldEnd;
  }

  int minuteAt(double y) {
    if (timeline) return (y * 60 / hour).round().clamp(0, 1439);
    for (final entry in layout.gaps.entries) {
      final gap = entry.value;
      if (y >= gap.top && y < gap.bottom) {
        final (a, b) = _gapBounds(entry.key, gap);
        return (a + (y - gap.top) * (b - a) / gap.height).round().clamp(
          0,
          1439,
        );
      }
    }
    int lo = 0, hi = 1439;
    while (lo < hi) {
      final m = (lo + hi) ~/ 2;
      if (position(m) < y) {
        lo = m + 1;
      } else {
        hi = m;
      }
    }
    return lo;
  }

  Slot? hit(DateTime date, double y) {
    if (!timeline) {
      for (int i = 0; i < lessons.length; i++) {
        if (y >= tops[i] && y < tops[i] + row) {
          return Slot(date, lesson: lessons[i]);
        }
      }
      return null;
    }
    if (y < 0 || y >= height) return null;
    final minute = (y * 60 / hour).floor();
    final duration = Slot.lessonAt(lessons, minute)?.span.duration ?? 45;
    final length = duration >= 5 && duration <= 300 ? duration : 45;
    // A tap chooses the centre of the new lesson. Keep the whole range in
    // this day, even when the user taps right above midnight.
    final quarters = ((minute - length ~/ 2 + 7) ~/ 15).clamp(
      0,
      (1440 - length) ~/ 15,
    );
    final start = quarters * 15;
    return Slot(date, span: Span(start, start + length));
  }

  static int _five(double minute) => (minute / 5).round() * 5;

  /// Moving an existing block uses its top edge, independent of tap centring.
  Slot? dropTime(DateTime date, double top, int duration) {
    final raw = timeline ? top * 60 / hour : minuteAt(top).toDouble();
    if (raw.round() < -2 || duration <= 0 || duration > 1440) return null;
    final minute = _five(raw).clamp(0, 1440 - duration);
    return Slot(date, span: Span(minute, minute + duration));
  }

  /// The week grid uses the leading lesson, the timeline uses the top edge
  /// projected into wall-clock time. A section-based course must keep its
  /// number of lessons even when dropped in a break or on the last row.
  Slot? dropCourse(
    DateTime date,
    Occurrence source, {
    required double top,
    required double leadingCenter,
  }) {
    final course = source.course;
    if (course == null) return null;
    if (course.custom != null) return dropTime(date, top, source.span.duration);

    final count = course.last - course.first + 1;
    if (count < 1 || count > lessons.length) return null;
    final int start;
    if (timeline) {
      final minute = dropTime(date, top, source.span.duration)?.span?.start;
      if (minute == null) return null;
      // Adjacent lessons can share an endpoint. An exact start wins.
      final exact = lessons.indexWhere((l) => l.span.start == minute);
      start = exact >= 0
          ? exact
          : lessons.indexOf(Slot.lessonAt(lessons, minute)!);
    } else {
      final target = hit(date, leadingCenter)?.lesson;
      if (target == null) return null;
      start = lessons.indexOf(target);
      if (start + count > lessons.length) return null;
    }
    final i = math.min(start, lessons.length - count);
    return Slot(date, lesson: lessons[i], lastLesson: lessons[i + count - 1]);
  }

  double topOf(Slot slot) =>
      timeline ? position(slot.span!.start) : tops[slot.lesson!.index - 1];
  double bottomOf(Slot slot) =>
      timeline ? position(slot.span!.end) : tops[slot.last! - 1] + row;

  /// dy is the total distance from pointer down. Changing drag direction
  /// returns to the original selection before extending the opposite edge.
  Slot stretch(Slot base, double dy) {
    if (dy == 0) return base;
    if (timeline) {
      final original = base.span!;
      final change = dy * 60 / hour;
      final start = dy < 0
          ? _five(
              original.start + change,
            ).clamp(math.max<int>(0, original.end - 1435), original.start)
          : original.start;
      final end = dy > 0
          ? _five(
              original.end + change,
            ).clamp(original.end, math.min<int>(1440, original.start + 1435))
          : original.end;
      return Slot(base.date, span: Span(start, end));
    }

    int closest(int index) {
      final target = tops[index] + dy;
      int result = index;
      for (var i = 0; i < tops.length; i++) {
        if ((tops[i] - target).abs() < (tops[result] - target).abs()) {
          result = i;
        }
      }
      return result;
    }

    final first = base.lesson!.index - 1;
    final last = base.last! - 1;
    return Slot(
      base.date,
      lesson: lessons[dy < 0 ? closest(first) : first],
      lastLesson: lessons[dy > 0 ? closest(last) : last],
    );
  }

  List<Block> blocks(List<Occurrence> entries) {
    final slots = <(int, int), List<Occurrence>>{};
    for (final e in entries) {
      (slots[(e.span.start, e.span.end)] ??= []).add(e);
    }
    final result = <Block>[];
    for (final group in slots.values) {
      if (group.length > 1) group.sort(CardGroup.frontFirst);
      var visible = group;
      if (group.length > 1 && group.any((e) => e.inactive)) {
        final current = group.where((e) => !e.inactive).toList();
        if (current.isNotEmpty) visible = current;
      }
      final item = visible.length == 1
          ? visible.first
          : visible.firstWhere(
              (e) => !e.cancelled,
              orElse: () => visible.first,
            );
      final course = item.course;
      final section = course != null && course.custom == null;
      final top = !timeline && section
          ? tops[course.first - 1]
          : position(item.span.start);
      var bottom = !timeline && section
          ? tops[course.last - 1] + row
          : position(math.min(1440, item.span.end));
      if (timeline && !realDuration && section) {
        bottom = math.min(height, top + row * (course.last - course.first + 1));
      }
      final block = Block._(visible, top, bottom);
      if (visible.length < group.length) {
        block._hasHidden = true;
        block._chain = [...visible, ...group.where((e) => e.inactive)];
      }
      result.add(block);
    }
    result.sort((a, b) {
      final span = a.first.span, other = b.first.span;
      final start = span.start.compareTo(other.start);
      return start != 0 ? start : span.end.compareTo(other.end);
    });
    // A single shared list per overlap chain avoids a quadratic list of
    // copies. Touching endpoints are separated even when a break is hidden.
    var end = -1;
    Block? previous;
    for (final block in result) {
      final span = block.first.span;
      if (previous != null && span.start < end) {
        final chain = previous._chain ??= [...previous.items];
        chain.addAll(block._chain ?? block.items);
        block._chain = chain;
      }
      end = math.max(end, span.end);
      previous = block;
    }
    return result;
  }

  /// Paint later starts first. Earlier and shorter classes then sit on top,
  /// while an off-week or cancelled class can never cover a current one.
  Iterable<Block> layers(List<Occurrence> entries) {
    if (entries.isEmpty) return const [];
    final ordered = blocks(entries);
    if (ordered.length == 1) return ordered;
    final normal = <Block>[], muted = <Block>[];
    var activeEnd = 0.0;
    for (final block in ordered) {
      block._covered = (activeEnd - block.top).clamp(0.0, block.height);
      if (!block.muted) activeEnd = math.max(activeEnd, block.bottom);
      (block.muted ? muted : normal).add(block);
    }
    return muted.reversed.followedBy(normal.reversed);
  }
}
