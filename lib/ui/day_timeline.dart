import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'dart:math' as math;
import '../domain/day.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'actions.dart';
import 'drag_frames.dart';
import 'schedule_card.dart';
import 'editor.dart';
import 'pending_card.dart';
import 'kit.dart';
import 'tablet_layout.dart';
import 'timeline_axis.dart';
import 'day_pager.dart';

class DayTimeline extends StatefulWidget {
  static const compactHeight = 300.0;

  const DayTimeline({
    super.key,
    required this.plan,
    this.position,
    required this.active,
    required this.barHeight,
    required this.header,
    required this.bottom,
    required this.style,
  });
  final DayPlan plan;
  final DayPosition? position;
  final Json style;
  final Widget? header;
  final double bottom, barHeight;
  final bool active;
  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> {
  late final ScrollController scroll = ScrollController(
    initialScrollOffset: initial(),
    keepScrollOffset: false,
  )..addListener(remember);

  void remember() {
    // Automatic placement after a resize is not a user-selected hour.
    if (widget.active &&
        (pinchStart > 0 || !alignOnLayout && !scroll.position.outOfRange)) {
      widget.position?.hour = (scroll.offset - topInset) / hour;
    }
  }

  final frames = DragFrames();
  final touches = <int, Offset>{};
  Slot? selected;
  late double hour, savedHour;
  double get configuredHour =>
      widget.style.real('dayHourHeight', 72).clamp(42, 156);
  double pinchStart = 0, oldHour = 0, anchor = 0;
  bool expanded = false;
  double topInset = 0;
  bool alignOnLayout = false;
  Size? outerSize;
  double viewport = 0;
  double center = 0;
  DayPlan get plan => widget.plan;

  @override
  void initState() {
    super.initState();
    hour = savedHour = configuredHour;
  }

  double initial() {
    final previous = widget.position?.hour;
    if (previous != null) return math.max(0, previous * hour + topInset);
    if (plan.current) {
      final now = (plan.now.hour + plan.now.minute / 60) * hour;
      final scale = MediaQuery.devicePixelRatioOf(context);
      // Match Android's integer-pixel scroll when the progress rule or
      // header leaves an odd number of pixels for the timeline.
      return math.max(0, ((now + topInset - center) * scale).round() / scale);
    }
    final lead = math.min(2 * hour, viewport * .26);
    return math.max(0, plan.firstVisibleStart * hour / 60 - lead);
  }

  @override
  void didUpdateWidget(DayTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active &&
        widget.active &&
        plan.current &&
        widget.position?.hour != null) {
      alignOnLayout = true;
    }
    if (pinchStart == 0 && configuredHour != savedHour) {
      hour = savedHour = configuredHour;
      alignOnLayout = true;
    }
    if (oldWidget.plan.date != plan.date ||
        oldWidget.plan.current != plan.current ||
        (oldWidget.header == null) != (widget.header == null)) {
      selected = null;
      expanded = false;
      alignOnLayout = true;
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  double get distance => (touches.values.first - touches.values.last).distance;
  double get focus => (touches.values.first.dy + touches.values.last.dy) / 2;
  double get contentHeight => hour * 24 + 20;

  void anchorPinch() {
    pinchStart = math.max(10, distance);
    oldHour = hour;
    anchor = (scroll.offset + focus - topInset) / hour;
  }

  void begin(PointerDownEvent event) {
    frames.request(context, event);
    touches[event.pointer] = event.localPosition;
    if (touches.length == 2 && scroll.hasClients) {
      setState(() {
        selected = null;
        anchorPinch();
        expanded = false;
      });
    }
  }

  void end(PointerEvent event) {
    touches.remove(event.pointer);
    if (pinchStart == 0) return;
    if (touches.length >= 2) {
      // After a third finger leaves, the remaining pair can be different.
      if (touches.length == 2) anchorPinch();
      return;
    }
    setState(() => pinchStart = 0);
    if (hour == savedHour) return;
    savedHour = hour;
    final m = context.read;
    m.style['dayHourHeight'] = hour;
    m.changed(sync: false);
  }

  void move(PointerMoveEvent event) {
    if (!touches.containsKey(event.pointer)) return;
    frames.request(context, event);
    touches[event.pointer] = event.localPosition;
    if (touches.length != 2 || pinchStart == 0 || !scroll.hasClients) return;
    final next = (oldHour * (distance / pinchStart)).clamp(42.0, 156.0);
    if (hour != next) setState(() => hour = next);
    // maxScrollExtent still describes the previous scale. At the new
    // scale the bottom padding leaves half the viewport after midnight.
    final end = math.max(0.0, topInset + contentHeight - viewport / 2);
    final offset = (topInset + anchor * hour - focus).clamp(0.0, end);
    if (scroll.offset != offset) scroll.jumpTo(offset);
  }

  void add(Slot slot) {
    setState(() => selected = null);
    editEntry(context, slot);
  }

  void open(BuildContext card, Occurrence item) {
    if (selected != null) setState(() => selected = null);
    showEvents(context, [item], false, anchor: entryAnchor(card));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = widget.bottom + MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(top: widget.barHeight),
      child: LayoutBuilder(
        builder: (context, box) {
          final space = box.maxHeight - bottom;
          final size = Size(box.maxWidth, space);
          if (outerSize != null && outerSize != size) alignOnLayout = true;
          outerSize = size;
          final compact = space < DayTimeline.compactHeight;
          final header = widget.header;
          final pinned = !compact && header != null;
          // A taller header changes the viewport. Reuse the laid-out cards.
          final content = _content(box.maxWidth);
          return Stack(
            fit: StackFit.expand,
            children: [
              // Lay out the summary first but paint it last. Its natural height
              // defines midnight without a second layout or a post-frame jump.
              Column(
                verticalDirection: VerticalDirection.up,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, viewport) =>
                          _timeline(viewport, bottom, compact, content),
                    ),
                  ),
                  if (pinned) _summary(header, space * .6),
                ],
              ),
              if (compact && header != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 190),
                    child: expanded
                        ? GestureDetector(
                            onVerticalDragEnd: (event) {
                              if ((event.primaryVelocity ?? 0) < 0) {
                                setState(() => expanded = false);
                              }
                            },
                            child: _summary(header, box.maxHeight * .66),
                          )
                        : Align(
                            alignment: Alignment.topRight,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 16, top: 6),
                              child: SoftGlass(
                                material: context.glass,
                                child: RotatedBox(
                                  quarterTurns: 1,
                                  child: PageAction(
                                    NexioSymbol.chevronForward,
                                    '展开',
                                    () => setState(() => expanded = true),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _summary(Widget header, double limit) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: limit),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: header,
    ),
  );

  Widget _timeline(
    BoxConstraints box,
    double bottom,
    bool compact,
    Widget content,
  ) {
    final usable = math.max(0.0, box.maxHeight - bottom);
    // A full timeline is centered in its viewport, including on the
    // right of a tablet. Only a floating summary takes over the top.
    center = compact ? usable / 2 : math.min(box.maxHeight / 2, usable - 10);
    // Only a short viewport needs extra travel to keep midnight clear of
    // the floating summary. A tall side pane starts directly at midnight.
    topInset = usable < DayTimeline.compactHeight && plan.current ? center : 0;
    viewport = usable;
    if (alignOnLayout) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients && pinchStart == 0) {
          scroll.jumpTo(initial().clamp(0.0, scroll.position.maxScrollExtent));
        }
        alignOnLayout = false;
      });
    }
    return Listener(
      onPointerDown: begin,
      onPointerMove: move,
      onPointerUp: end,
      onPointerCancel: end,
      child: NexioTopBarScroll(
        active: widget.active,
        child: SingleChildScrollView(
          dragStartBehavior: DragStartBehavior.down,
          key: const ValueKey('day-timeline'),
          clipBehavior: Clip.none,
          controller: scroll,
          physics: pinchStart == 0
              ? MiuixBounce.fromDown
              : const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: topInset, bottom: bottom + usable / 2),
          child: widget.style.str('wallpaper').isEmpty
              ? RepaintBoundary(child: content)
              : content,
        ),
      ),
    );
  }

  Widget _content(double available) {
    const rail = 36.0;
    const inset = 2.0;
    final end = TabletLayout.of(context).tablet ? 24.0 : 16.0;
    final width = math.max(1.0, available - rail - end);
    final axis = GridAxis(
      plan.timetable.lessons,
      plan.events,
      timeline: true,
      hour: hour,
    );
    final columns = plan.columns(minimumMinutes: (32 * 60 / hour).ceil());
    final current = plan.current;
    final now = plan.now.hour * 60 + plan.now.minute;
    final style = {...widget.style, 'timeline': true};
    final glass = context.usesWallpaperGlass(style);
    return SizedBox(
      height: contentHeight,
      child: Stack(
        children: [
          Positioned.fill(
            left: rail,
            right: end,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                if (pinchStart != 0) return;
                final slot = axis.hit(plan.date, d.localPosition.dy);
                if (slot == null) return;
                setState(() {
                  selected = slot;
                });
              },
            ),
          ),
          Positioned(
            left: 0,
            right: end,
            top: 0,
            height: hour * 24,
            child: TimelineAxis(
              rail: rail,
              hour: hour,
              ink: context.ink,
              dark: context.dark,
            ),
          ),
          for (final row in columns)
            Positioned(
              top: math.min(hour * 24 - 28, row.start * hour / 60) + inset,
              left: rail + inset + row.index * width / row.count,
              width: math.max(1, width / row.count - 2 * inset),
              height: math.max(
                28,
                (row.end - row.start) * hour / 60 - 2 * inset,
              ),
              child: Builder(
                builder: (card) => ScheduleCard(
                  block: Block.single(
                    row.item,
                    0,
                    (row.end - row.start) * hour / 60,
                  ),
                  style: style,
                  wallpaper: glass,
                  textScale: 1.2,
                  onTap: () => open(card, row.item),
                ),
              ),
            ),
          PendingCard(
            key: const ValueKey('day-add'),
            axis: axis,
            slot: selected,
            left: rail,
            width: width,
            style: widget.style,
            onResize: (slot) => setState(() => selected = slot),
            onCreate: add,
          ),
          TimelineNow(
            visible: current,
            rail: rail,
            minute: now,
            y: now * hour / 60,
          ),
        ],
      ),
    );
  }
}
