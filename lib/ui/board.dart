import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;

import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'kit.dart';
import 'actions.dart';
import 'chrome.dart';
import 'schedule_card.dart';
import 'drag_preview.dart';
import 'pending_card.dart';
import 'timeline_axis.dart';
import '../domain/special.dart';
import 'special_band.dart';
import 'week_labels.dart';
import 'week_tiles.dart';
import 'week_grid_layout.dart';
import 'week_scroll.dart';

typedef OnMove = String? Function(Occurrence event, Slot slot);
typedef OnEvents =
    void Function(List<Occurrence> events, bool longPress, Rect? anchor);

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
  @override
  State<WeekBoard> createState() => WeekBoardState();
}

class WeekBoardState extends State<WeekBoard>
    with SingleTickerProviderStateMixin {
  Slot? selected;
  ({
    String id,
    DateTime date,
    Rect start,
    Offset velocity,
    bool paste,
    Occurrence? source,
  })?
  _settling;
  AnimationController? _impact;
  double _header = 0;

  // The overlay has gone by this point. Move the actual card from the last
  // pointer position so the source and destination are never both visible.
  void settle(
    String id,
    DateTime date,
    Rect from, {
    Offset velocity = Offset.zero,
    bool paste = false,
    Occurrence? source,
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
      upperBound: SettlingCourse.maxTime,
    );
    setState(
      () => _settling = (
        id: id,
        date: date,
        start: origin & from.size,
        velocity: velocity,
        paste: paste,
        source: source,
      ),
    );
    final end = paste ? SettlingCourse.maxTime : SettlingCourse.dragTime;
    clock.value = 0;
    clock
        .animateTo(end, duration: Duration(milliseconds: end.toInt()))
        .then((_) => setState(() => _settling = null));
  }

  late WeekGridLayout _layout;
  WeekScrollController? _controller;
  bool get timeline => widget.viewport.timeline;
  double get hourHeight => widget.viewport.scale;

  Rect _global(Rect rect) {
    final box = context.findRenderObject()! as RenderBox;
    return rect.shift(
      box.localToGlobal(Offset(0, _header - _controller!.offset)),
    );
  }

  // A neighbouring week can have a different weekend, routine and offset.
  CourseDrop? dropAt(Offset topLeft, Rect source, Occurrence event) {
    final scroll = _controller;
    if (scroll == null || !scroll.hasClients) return null;
    final box = context.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(topLeft);
    final y = point.dy + math.min(scroll.axis.row, source.height) / 2;
    if (y < _header || y >= box.size.height) return null;
    final shift = Offset(0, scroll.offset - _header);
    final drop = _layout.drop(point + shift, source.size, event);
    if (drop == null || widget.viewport.schedule.isPause(drop.slot.date)) {
      return null;
    }
    return (
      week: widget.week,
      slot: drop.slot,
      bounds: drop.bounds,
      origin: (box.globalToLocal(source.topLeft) + shift) & source.size,
    );
  }

  Future<void> holdEmpty(Offset point) async {
    final slot = _layout.hit(point);
    if (slot == null) return;
    if (timeline) return create(slot);
    clearSelection();
    final copied = widget.viewport.copied;
    final id = await showEmptySlot(
      context,
      slot,
      _global(_layout.slotBounds(slot)),
      copied: copied,
      onCreate: widget.onCreate,
    );
    if (id == null || !mounted || copied == null) return;
    final source = _layout.sourceOf(copied.id);
    if (source != null) settle(id, slot.date, _global(source), paste: true);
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

  Widget _card(
    Block block,
    Rect rect, {
    required Json style,
    required bool glass,
    required bool activeDay,
    required bool haptic,
  }) {
    final item = block.first;
    final draggable =
        item.course != null &&
        item.source == widget.viewport.schedule.name &&
        !block.muted &&
        block.items.length == 1;
    final now = widget.now;
    final scale = _layout.wide ? 1.12 : 1.0;
    void open(bool hold) {
      clearSelection();
      widget.onEvents(hold ? block.items : block.details, hold, _global(rect));
    }

    final card = ScheduleCard(
      block: block,
      style: style,
      wallpaper: glass,
      active:
          activeDay &&
          block.items.any(
            (e) =>
                e.course != null &&
                !e.inactive &&
                !e.cancelled &&
                !e.start.isAfter(now) &&
                e.end.isAfter(now),
          ),
      textScale: scale,
      onTap: () => open(false),
      onLongPress: draggable || block.muted ? null : () => open(true),
    );
    if (!draggable) return card;

    // A neighbouring week may unmount this board during the drag. Capture
    // the styling here, build the floating card only once the gesture wins.
    final theme = Theme.of(context);
    final target = widget.target;
    final measured = timeline || item.course!.custom != null;
    final cancel = widget.onCancel;
    Widget preview() => LiftedCourse(
      child: ScheduleCard(
        floating: true,
        block: block,
        style: style,
        wallpaper: glass,
        textScale: scale,
      ),
    );
    return LongPressDraggable<Occurrence>(
      key: ValueKey('drag-${item.id}-${item.date.iso}'),
      data: item,
      delay: const Duration(milliseconds: 320),
      hapticFeedbackOnStart: haptic,
      maxSimultaneousDrags: 1,
      feedback: Builder(
        builder: (_) => Material(
          type: MaterialType.transparency,
          child: Theme(
            data: theme,
            child: SizedBox.fromSize(
              size: rect.size,
              child: measured
                  ? DragClock(target: target, child: preview())
                  : preview(),
            ),
          ),
        ),
      ),
      childWhenDragging: const SizedBox.shrink(),
      // Flutter inserts the avatar immediately after measuring its anchor.
      // Put the blur below that avatar so there is only one floating card.
      dragAnchorStrategy: (draggable, context, position) {
        final offset = childDragAnchorStrategy(draggable, context, position);
        clearSelection();
        widget.onLift(item, _global(rect));
        return offset;
      },
      onDraggableCanceled: (_, offset) => cancel(offset),
      child: card,
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final schedule = m.schedule;
    final week = widget.week.clamp(1, schedule.weeks);
    final appearance = widget.style;
    final dates = schedule.visibleDates(week, m.library.agenda);
    final days = dates.map(schedule.day).toList();
    final entries = [
      for (final day in days)
        day.entries(
          preview: true,
          includeSpecial: timeline,
          agenda: m.library.agenda,
        ),
    ];
    final planDate = dates.first;
    final activities = timeline
        ? <Json>[]
        : objects(schedule.routine.forDate(planDate)['specialBlocks']);
    final columnDays = [for (final day in days) day.courseDate.weekday];
    final daysOfWeek = [for (final day in days) day.lessons];
    final now = widget.now;
    final minutes = now.hour * 60 + now.minute;
    // The smart weekend can open next week while today is still in this one.
    final currentWeek = timeline && week == schedule.weekAt(now);
    final activeDay = dates.indexOf(now.date);
    final focusDay = dates.indexOf(selected?.date ?? now.date);
    final railDay = focusDay < 0 ? 0 : focusDay;
    final lessons = daysOfWeek[railDay];
    final chrome = ScheduleChrome(context, appearance);
    final labelColor = chrome.ink;
    final useGlass = context.usesWallpaperGlass(appearance);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = WeekGridLayout.isWide(box.maxWidth);
        final style = wide
            ? {...appearance, 'radius': appearance.real('radius', 10) * 1.3}
            : appearance;
        final railWidth = WeekGridLayout.railWidth(wide);
        final inset = WeekGridLayout.startInset(wide);
        final header = _header = WeekScrollView.gridTop(widget.barHeight, wide);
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
        final scroll = _controller ??= WeekScrollController(
          widget.viewport,
          initialMinute: currentWeek ? minutes : 0,
        );
        scroll
          ..axis = axis
          ..header = header;
        final layout = _layout = WeekGridLayout(
          width: box.maxWidth,
          dates: dates,
          axes: axes,
          entries: entries,
        );
        final WeekGridLayout(:rail, :letter, :cellWidth, :layers) = layout;
        final bottom = math.max(
          175.0,
          MediaQuery.paddingOf(context).bottom + 110,
        );
        final landing = _settling;
        final day = landing == null ? -1 : dates.indexOf(landing.date);
        final dropped = day < 0 ? null : layout.find(day, landing!.id);
        final haptic = m.prefs.flag('haptic', true);
        Widget card(int i, Block block, Rect box) => _card(
          block,
          box,
          style: style,
          glass: useGlass,
          activeDay: activeDay == i,
          haptic: haptic,
        );
        final destination = dropped == null
            ? null
            : layout.bounds(day, dropped);
        final source = landing?.source;
        WeekTile course(int i, Block block) {
          final rect = layout.bounds(i, block);
          final item = block.first;
          final reveal =
              source != null &&
              item.inactive &&
              item.date == source.date &&
              item.span.start == source.span.start &&
              item.span.end == source.span.end &&
              block.items.any((e) => e.id != source.id);
          final child = card(i, block, rect);
          return WeekTile(
            rect: rect,
            inactive: item.inactive,
            child: LandingRipple(
              clock: destination == null ? null : _impact,
              paste: landing?.paste ?? false,
              distance: destination == null
                  ? 0
                  : (rect.center - destination.center).distance *
                        MediaQuery.devicePixelRatioOf(context),
              child: reveal
                  ? RevealedCourse(clock: _impact!, child: child)
                  : child,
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
                    wide: wide,
                    minute: activeDay == railDay ? minutes : null,
                  ),
                ),
              ),
            ] else
              Positioned.fill(
                left: inset,
                child: TimelineAxis(
                  rail: railWidth,
                  hour: hourHeight,
                  ink: labelColor,
                  dark: chrome.dark,
                ),
              ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => select(layout.hit(d.localPosition)),
                onLongPressStart: (d) => holdEmpty(d.localPosition),
              ),
            ),
            Positioned.fill(
              child: WeekTiles(
                key: ValueKey((schedule, planDate, timeline)),
                settling: landing != null,
                tiles: {
                  for (int i = 0; i < dates.length; i++)
                    for (final b in layers[i])
                      if (b != dropped)
                        ValueKey((i, b.first.course != null, b.first.id)):
                            course(i, b),
                  for (final band in axis.layout.bands)
                    ValueKey((
                      band.block['id'],
                      band.row.span.start,
                      band.row.span.end,
                    )): WeekTile(
                      rect: Rect.fromLTWH(
                        rail,
                        band.row.top,
                        cellWidth * dates.length,
                        band.row.height,
                      ),
                      fadeOnly: true,
                      child: SpecialBand(
                        block: band.block,
                        days: columnDays,
                        style: style,
                        chrome: chrome,
                        active:
                            minutes >= band.row.span.start &&
                            minutes < band.row.span.end,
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
                },
              ),
            ),
            if (dropped != null && landing != null && destination != null)
              SettlingCourse(
                key: ValueKey(landing),
                from: landing.start,
                to: destination,
                velocity: landing.velocity,
                paste: landing.paste,
                clock: _impact!,
                child: card(day, dropped, destination),
              ),
            CourseLanding(target: widget.target, week: week, style: style),
            PendingCard(
              key: const ValueKey('week-add'),
              axis: axis,
              slot: canSelect ? slot : null,
              left: layout.left(dayIndex),
              width: cellWidth,
              style: style,
              onResize: (slot) => setState(() => selected = slot),
              onCreate: create,
            ),
            if (timeline)
              TimelineNow(
                visible: currentWeek,
                rail: railWidth,
                inset: inset,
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
          child: SizedBox(
            height: axis.height,
            child: Padding(
              padding: EdgeInsets.only(right: WeekGridLayout.endInset(wide)),
              child: grid,
            ),
          ),
        );
      },
    );
  }
}
