import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ValueListenable;
import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'kit.dart';
import 'chrome.dart';
import 'schedule_card.dart';
import 'drag_preview.dart';
import 'pending_card.dart';
import 'timeline_axis.dart';
import '../domain/special.dart';
import 'special_band.dart';
import 'week_labels.dart';

typedef OnMove = String? Function(Occurrence event, Slot slot);
typedef OnEvents =
    void Function(List<Occurrence> events, bool longPress, Rect? anchor);

/// Adjacent weeks keep the same vertical position while they slide. Each
/// page needs its own controller because both are mounted during the gesture.
class WeekViewport {
  WeekViewport(this.schedule, this.timeline, this.scale);
  final Schedule schedule;
  final bool timeline;
  final double scale;
  double? offset;
}

class WeekBoard extends StatefulWidget {
  const WeekBoard({
    super.key,
    required this.week,
    required this.barHeight,
    required this.viewport,
    required this.style,
    required this.now,
    required this.onCreate,
    required this.onEvents,
    required this.onLift,
    required this.target,
    required this.onCancel,
    required this.onDate,
  });
  final int week;
  final double barHeight;
  final WeekViewport viewport;
  final Json style;
  final DateTime now;
  final ValueChanged<Slot> onCreate;
  final OnEvents onEvents;
  final void Function(Occurrence, Rect) onLift;
  final ValueListenable<CourseDrop?> target;
  final ValueChanged<Offset> onCancel;
  final ValueChanged<DateTime> onDate;
  @override
  State<WeekBoard> createState() => WeekBoardState();
}

class WeekBoardState extends State<WeekBoard>
    with SingleTickerProviderStateMixin {
  Slot? selected;
  ({String id, DateTime date, Rect start, Offset velocity})? _settling;
  AnimationController? _impact;
  double _header = 0;

  // The overlay has gone by this point. Move the actual card from the last
  // pointer position so the source and destination are never both visible.
  void settle(
    String id,
    DateTime date,
    Rect from, {
    Offset velocity = Offset.zero,
  }) {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    final box = context.findRenderObject();
    final scroll = _controller;
    if (box is! RenderBox ||
        !box.hasSize ||
        scroll == null ||
        !scroll.hasClients) {
      return;
    }
    final origin =
        box.globalToLocal(from.topLeft) + Offset(0, scroll.offset - _header);
    final clock = _impact ??= AnimationController(
      vsync: this,
      duration: SettlingCourse.duration,
      upperBound: SettlingCourse.duration.inMilliseconds.toDouble(),
    );
    setState(
      () => _settling = (
        id: id,
        date: date,
        start: origin & from.size,
        velocity: velocity,
      ),
    );
    clock.forward(from: 0).then((_) => setState(() => _settling = null));
  }

  late CourseDrop? Function(Offset, Rect, Occurrence) dropAt;
  ScrollController? _controller;
  bool get timeline => widget.viewport.timeline;
  double get hourHeight => widget.viewport.scale;

  ScrollController attach(double height, int minutes, bool current) {
    final view = widget.viewport;
    final initial = view.offset ??= timeline && current
        ? math.max(0, minutes * hourHeight / 60 - height / 2)
        : 0;
    final scroll = ScrollController(
      initialScrollOffset: initial,
      keepScrollOffset: false,
    );
    scroll.addListener(() {
      final position = scroll.position;
      if (position.hasContentDimensions && !position.outOfRange) {
        view.offset = position.pixels;
      }
    });
    return scroll;
  }

  @override
  void dispose() {
    _impact?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(WeekBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewport != widget.viewport) {
      _controller?.dispose();
      _controller = null;
      selected = null;
      _impact?.stop();
      _settling = null;
    }
    if (oldWidget.week != widget.week) selected = null;
  }

  void clearSelection() {
    if (selected != null) setState(() => selected = null);
  }

  void create(Slot slot) {
    clearSelection();
    widget.onCreate(slot);
  }

  void select(Slot? slot) {
    if (slot != null && slot == selected) {
      create(slot);
    } else {
      setState(() => selected = slot);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final schedule = m.schedule;
    final week = widget.week.clamp(1, schedule.weeks);
    final style = widget.style;
    final dayCount = schedule.dayCount(week, agenda: m.library.agenda);
    final dates = [
      for (int i = 1; i <= dayCount; i++) schedule.dateOf(week, i),
    ];
    final entries = [
      for (final date in dates)
        schedule.on(
          date,
          preview: true,
          includeSpecial: timeline,
          agenda: m.library.agenda,
        ),
    ];
    final planDate = dates.first;
    final activities = timeline
        ? <Json>[]
        : objects(schedule.routine.forDate(planDate)['specialBlocks']);
    final columnDays = [
      for (final date in dates)
        (schedule.holidayOn(date)?.follow ?? date).weekday,
    ];
    final daysOfWeek = dates.map(schedule.lessonsOn).toList();
    final now = widget.now;
    final minutes = now.hour * 60 + now.minute;
    final activeDay = dates.indexOf(now.date);
    final focusDay = dates.indexOf(selected?.date ?? now.date);
    final railDay = focusDay < 0 ? 0 : focusDay;
    final lessons = daysOfWeek[railDay];
    final chrome = ScheduleChrome(context, style);
    final labelColor = chrome.ink;
    final useGlass =
        style.str('wallpaper').isNotEmpty && style.flag('cardGlass', true);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 600;
        final rail = wide ? 53.0 : 36.0;
        final cellWidth = (box.maxWidth - rail) / dates.length;
        final gap = wide ? 5.0 : 3.0;
        final daysHeight = WeekScrollView.weekdayHeight(wide);
        final header = _header = widget.barHeight + daysHeight;
        final scroll = _controller ??= attach(
          box.maxHeight - header,
          minutes,
          week == m.currentWeek,
        );
        final reserved = MediaQuery.paddingOf(context).bottom + (wide ? 8 : 98);
        final bands = lessons.map((e) => e.period).toSet().length;
        final separators = style.flag('dividers', true) ? (bands - 1) * 24 : 0;
        final autoHeight = wide || box.maxHeight > 920
            ? ((box.maxHeight - header - reserved - separators) /
                      lessons.length)
                  .clamp(48.0, 98.0)
            : 54.0;
        final axes = GridAxis.week(
          daysOfWeek,
          entries,
          timeline: timeline,
          hour: hourHeight,
          row: style.real('rowHeight', autoHeight).clamp(32, 150),
          dividers: style.flag('dividers', true),
          realDuration: style.flag('realDuration', true),
          special: activities,
        );
        final axis = axes[railDay];
        final letter = wide
            ? 15.0
            : cellWidth < 39
            ? 12.0
            : 13.5;
        final bottom = MediaQuery.paddingOf(context).bottom + 110;
        final landing = _settling;
        final layers = [
          for (int i = 0; i < dates.length; i++) axes[i].layers(entries[i]),
        ];
        Rect bounds(int i, Block block) => Rect.fromLTWH(
          rail + i * cellWidth + gap / 2,
          block.top + 2,
          math.max(1.0, cellWidth - gap),
          math.max(9.0, block.height - 4),
        );
        final day = landing == null ? -1 : dates.indexOf(landing.date);
        final dropped = day < 0
            ? null
            : layers[day]
                  .where((block) => block.items.any((e) => e.id == landing!.id))
                  .firstOrNull;
        final center = dropped == null ? null : bounds(day, dropped).center;
        Widget? moving;
        Widget? course(int i, Block block) {
          final destination = bounds(i, block);
          final Rect(:width, :height) = destination;
          final item = block.first;
          final cancel = widget.onCancel;
          Rect? anchor() {
            final render = context.findRenderObject();
            if (render is! RenderBox || !render.hasSize || !scroll.hasClients) {
              return null;
            }
            final offset = render.localToGlobal(
              Offset(
                rail + i * cellWidth + gap / 2,
                header + block.top + 2 - scroll.offset,
              ),
            );
            return offset & Size(width, height);
          }

          final card = ScheduleCard(
            block: block,
            stacked: true,
            style: style,
            wallpaper: useGlass,
            active:
                activeDay == i &&
                block.items.any(
                  (e) =>
                      e.course != null &&
                      !e.inactive &&
                      !e.cancelled &&
                      !e.start.isAfter(now) &&
                      e.end.isAfter(now),
                ),
            textScale: wide ? 1.12 : 1,
            onTap: () {
              clearSelection();
              widget.onEvents(block.details, false, anchor());
            },
          );
          final feedback = ScheduleCard(
            floating: true,
            block: block,
            style: style,
            wallpaper: useGlass,
            textScale: wide ? 1.12 : 1,
          );
          final child =
              item.course == null ||
                  item.source != schedule.name ||
                  item.inactive ||
                  item.cancelled ||
                  block.items.length > 1
              ? GestureDetector(
                  onLongPress: () {
                    clearSelection();
                    widget.onEvents(block.items, true, anchor());
                  },
                  child: card,
                )
              : LongPressDraggable<Occurrence>(
                  key: ValueKey('drag-${item.id}-${dates[i].iso}'),
                  data: item,
                  delay: const Duration(milliseconds: 420),
                  hapticFeedbackOnStart: m.prefs.flag('haptic', true),
                  maxSimultaneousDrags: 1,
                  feedback: Material(
                    type: MaterialType.transparency,
                    child: Theme(
                      data: Theme.of(context),
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: timeline || item.course?.custom != null
                            ? DragClock(target: widget.target, child: feedback)
                            : feedback,
                      ),
                    ),
                  ),
                  childWhenDragging: const SizedBox.shrink(),
                  onDragStarted: () {
                    clearSelection();
                    final rect = anchor();
                    if (rect != null) widget.onLift(item, rect);
                  },
                  onDraggableCanceled: (_, offset) => cancel(offset),
                  child: card,
                );
          if (block == dropped && landing != null) {
            moving = SettlingCourse(
              key: ValueKey(landing),
              from: landing.start,
              to: destination,
              velocity: landing.velocity,
              clock: _impact!,
              child: child,
            );
            return null;
          }
          return Positioned.fromRect(
            rect: destination,
            child: center == null
                ? child
                : LandingRipple(
                    clock: _impact!,
                    distance:
                        (destination.center - center).distance *
                        MediaQuery.devicePixelRatioOf(context),
                    child: child,
                  ),
          );
        }

        final slot = selected;
        final dayIndex = slot == null ? -1 : dates.indexOf(slot.date);
        final canSelect =
            dayIndex >= 0 &&
            (timeline
                ? slot!.span != null
                : slot!.last != null && slot.last! <= axis.tops.length);
        Slot? hit(Offset offset) {
          final index = ((offset.dx - rail) / cellWidth).floor();
          if (index < 0 || index >= dayCount) return null;
          return axes[index].hit(dates[index], offset.dy);
        }

        // A neighboring week may show a different number of days, a
        // different period grid and an independent vertical scroll offset.
        dropAt = (topLeft, source, event) {
          final render = context.findRenderObject();
          if (!mounted ||
              render is! RenderBox ||
              !render.hasSize ||
              !scroll.hasClients) {
            return null;
          }
          final origin = render.globalToLocal(topLeft);
          final x = origin.dx + source.width / 2;
          final y = origin.dy + math.min(axis.row, source.height) / 2;
          if (y < header || y >= render.size.height) return null;
          final gridY = y + scroll.offset - header;
          if (gridY < 0 || gridY >= axis.height) return null;
          final clamped = x.clamp(rail, render.size.width - 0.01);
          final index = ((clamped - rail) / cellWidth).floor();
          if (schedule.isPause(dates[index])) return null;
          final column = axes[index];
          final slot = column.dropCourse(
            dates[index],
            event,
            top: origin.dy + scroll.offset - header - 2,
            leadingCenter: gridY,
          );
          final span = slot?.range;
          if (slot == null || span == null) return null;
          // On a timeline the moving mask is the size of the original
          // meeting, even if the destination spans a longer break.
          final section = !timeline && slot.lesson != null;
          final top = section
              ? column.topOf(slot)
              : column.position(span.start);
          final end = section
              ? column.bottomOf(slot)
              : column.position(span.start + event.span.duration);
          return (
            week: week,
            slot: slot,
            origin:
                (render.globalToLocal(source.topLeft) +
                    Offset(0, scroll.offset - header)) &
                source.size,
            bounds: Rect.fromLTWH(
              rail + cellWidth * index,
              top,
              cellWidth,
              math.max(13.0, end - top),
            ),
          );
        };

        final grid = Stack(
          clipBehavior: Clip.none,
          children: [
            if (!timeline) ...[
              Positioned.fill(
                child: IgnorePointer(
                  child: SectionGuides(
                    axis: axis,
                    rail: rail,
                    columns: dates.length,
                    letter: letter,
                    chrome: chrome,
                    style: style,
                    glass: useGlass,
                    minute: activeDay == railDay ? minutes : null,
                  ),
                ),
              ),
            ] else
              Positioned.fill(
                child: TimelineAxis(
                  rail: rail,
                  hour: hourHeight,
                  ink: labelColor,
                  dark: chrome.dark,
                ),
              ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => select(hit(d.localPosition)),
                onLongPressStart: (d) {
                  final target = hit(d.localPosition);
                  if (target != null) create(target);
                },
              ),
            ),
            for (int i = 0; i < dates.length; i++)
              for (final b in layers[i]) ?course(i, b),
            for (final band in axis.layout.bands)
              Positioned(
                top: band.row.top,
                height: band.row.height,
                left: rail + 2,
                right: 4,
                child: SpecialBand(
                  block: band.block,
                  days: columnDays,
                  ink: labelColor,
                  onChanged: (items) {
                    band.block['items'] = items;
                    schedule.routine = schedule.routine.withBlocks(
                      planDate,
                      activities,
                    );
                    m.changed();
                  },
                ),
              ),
            ?moving,
            CourseLanding(target: widget.target, week: week, style: style),
            PendingCard(
              key: const ValueKey('week-add'),
              axis: axis,
              slot: canSelect ? slot : null,
              left: rail + cellWidth * dayIndex,
              width: cellWidth,
              style: style,
              onResize: (slot) => setState(() => selected = slot),
              onCreate: create,
            ),
            if (timeline && activeDay >= 0)
              TimelineNow(
                rail: rail,
                minute: minutes,
                y: axis.position(minutes),
              ),
          ],
        );
        return WeekScrollView(
          chrome: chrome,
          wallpaper: style.str('wallpaper').isNotEmpty,
          barHeight: widget.barHeight,
          wide: wide,
          scrollKey: ObjectKey(widget.viewport),
          controller: scroll,
          bottom: bottom,
          weekdays: WeekdayRow(
            dates: dates,
            rail: rail,
            letter: letter,
            today: now.date,
            labelColor: labelColor,
            onDate: widget.onDate,
          ),
          child: SizedBox(height: axis.height, child: grid),
        );
      },
    );
  }
}
