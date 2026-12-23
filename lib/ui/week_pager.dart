import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart' show VelocityTracker;
import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'board.dart';
import 'drag_preview.dart';
import 'page_switch.dart';
import 'kit.dart';
import 'shift_board.dart';

/// Keep one drop target across all weeks. The source card can leave the
/// viewport while the drag avatar remains in the root overlay.
class WeekPager extends StatefulWidget {
  const WeekPager({
    super.key,
    required this.week,
    required this.barHeight,
    required this.now,
    required this.style,
    required this.onChanged,
    required this.onEvents,
    required this.onMove,
    required this.onDate,
    required this.onCreate,
    required this.dragging,
  });
  final int week;
  final double barHeight;
  final DateTime now;
  final Json style;
  final ValueChanged<int> onChanged;
  final OnEvents onEvents;
  final OnMove onMove;
  final ValueChanged<DateTime> onDate;
  final ValueChanged<Slot> onCreate;
  final ValueNotifier<WeekDrag?> dragging;

  @override
  State<WeekPager> createState() => _WeekPagerState();
}

class _WeekPagerState extends State<WeekPager> {
  final boards = <int, GlobalKey<WeekBoardState>>{};
  final target = ValueNotifier<CourseDrop?>(null);
  Timer? dwell;
  WeekViewport? viewport;
  int direction = 0;
  int? turningTo;
  ({Occurrence item, Rect anchor, Schedule schedule})? held;
  Offset? pending, latest;
  VelocityTracker? velocity;

  void lift(Occurrence item, Rect anchor) {
    cancel();
    held = (item: item, anchor: anchor, schedule: context.read.schedule);
  }

  void cancel() {
    dwell?.cancel();
    dwell = null;
    direction = 0;
    turningTo = null;
    held = null;
    pending = latest = null;
    velocity = null;
    if (mounted) {
      target.value = null;
      widget.dragging.value = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = context.model;
    if (held != null &&
        (model.schedule != held!.schedule ||
            model.comparing ||
            (turningTo ?? widget.week) > model.schedule.weeks)) {
      final old = held;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && held == old) cancel();
      });
    }
  }

  @override
  void dispose() {
    dwell?.cancel();
    target.dispose();
    super.dispose();
  }

  void track(DragTargetDetails<Occurrence> details) {
    final lift = held;
    if (lift == null || lift.item != details.data || pending != null) return;
    latest = details.offset;
    final viewport = context.findRenderObject() as RenderBox;
    final pos = viewport.globalToLocal(
      details.offset + Offset(lift.anchor.width / 2, 0),
    );
    final width = viewport.size.width;
    final zone = math.min(32.0, width * .1);
    // A stationary long press on the first or last column opens its menu.
    final moved = (details.offset - lift.anchor.topLeft).distance >= 12;
    final next = !moved
        ? 0
        : pos.dx <= zone
        ? -1
        : pos.dx >= width - zone
        ? 1
        : 0;
    edge(next);
    if (moved || widget.dragging.value != null) {
      final destination = widget.week + next;
      widget.dragging.value = (
        origin: lift.item.week,
        direction: destination >= 1 && destination <= lift.schedule.weeks
            ? next
            : 0,
      );
    }
    target.value = (!moved || next != 0 || turningTo != null)
        ? null
        : boards[widget.week]?.currentState?.dropAt(
            details.offset,
            lift.anchor,
            lift.item,
          );
  }

  void edge(int next) {
    if (next == direction) return;
    direction = next;
    dwell?.cancel();
    arm();
  }

  void arm() {
    if (direction == 0 ||
        turningTo != null ||
        held == null ||
        pending != null) {
      return;
    }
    final week = widget.week + direction;
    if (week < 1 || week > context.read.schedule.weeks) return;
    dwell = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || held == null || week > context.read.schedule.weeks) {
        return;
      }
      turningTo = week;
      widget.onChanged(week);
    });
  }

  void settled(int index) {
    if (turningTo == null) return;
    turningTo = null;
    final active = widget.dragging.value;
    final next = index + 1 + direction;
    if (active != null && (next < 1 || next > context.read.schedule.weeks)) {
      widget.dragging.value = (origin: active.origin, direction: 0);
    }
    final drop = pending;
    if (drop == null) {
      arm();
    } else {
      // The pager may just have replaced a temporary page. Use geometry
      // after layout, including the destination's weekend visibility.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pending == drop) finish(drop);
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  void release(DragTargetDetails<Occurrence> details) {
    if (held?.item != details.data) return;
    edge(0);
    if (turningTo != null) {
      pending = details.offset;
    } else {
      finish(details.offset);
    }
  }

  void interrupt(Offset? topLeft) {
    if (!mounted) return;
    final lift = held;
    cancel();
    if (lift == null || topLeft == null || lift.item.week != widget.week) {
      return;
    }
    boards[widget.week]?.currentState?.settle(
      lift.item.id,
      lift.item.date,
      topLeft & lift.anchor.size,
    );
  }

  void finish(Offset topLeft) {
    final lift = held;
    final speed = pending == null
        ? velocity?.getVelocity().pixelsPerSecond ?? Offset.zero
        : Offset.zero;
    cancel();
    if (lift == null ||
        lift.schedule != context.read.schedule ||
        context.read.comparing) {
      return;
    }
    final src = lift.item;
    final board = boards[widget.week]?.currentState;
    if (board == null) return;
    final slot = board.dropAt(topLeft, lift.anchor, src)?.slot;
    final stationary =
        src.week == widget.week &&
        (topLeft - lift.anchor.topLeft).distance < 12;
    if (stationary ||
        slot != null &&
            slot.date == src.date &&
            (slot.lesson?.index == src.course?.first ||
                slot.span?.start == src.span.start)) {
      widget.onEvents([src], true, lift.anchor);
      return;
    }
    if (slot != null) {
      final id = widget.onMove(src, slot);
      if (id != null) {
        board.settle(
          id,
          slot.date,
          topLeft & lift.anchor.size,
          velocity: speed,
        );
        return;
      }
    }
    if (src.week == widget.week) {
      board.settle(src.id, src.date, topLeft & lift.anchor.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final timeline = widget.style.flag('timeline');
    final height = widget.style.real('hourHeight', 72).clamp(42.0, 158.0);
    if (viewport?.schedule != model.schedule ||
        viewport?.timeline != timeline ||
        (timeline && viewport?.scale != height)) {
      viewport = WeekViewport(model.schedule, timeline, height);
    }
    return Listener(
      onPointerMove: (e) {
        if (held == null) return;
        (velocity ??= VelocityTracker.withKind(
          e.kind,
        )).addPosition(e.timeStamp, e.position);
      },
      onPointerUp: (e) => velocity?.addPosition(e.timeStamp, e.position),
      onPointerCancel: (_) => interrupt(latest),
      child: DragTarget<Occurrence>(
        onWillAcceptWithDetails: (d) =>
            d.data.course != null && !model.comparing,
        onMove: track,
        onLeave: (_) => edge(0),
        onAcceptWithDetails: release,
        builder: (context, _, _) => HorizontalPageSwitch(
          index: widget.week - 1,
          count: model.schedule.weeks,
          onChanged: (index) => widget.onChanged(index + 1),
          onSettled: settled,
          builder: (c, i) => NexioTopBarScroll(
            active: i + 1 == widget.week,
            child: c.model.comparing
                ? ShiftBoard(
                    week: i + 1,
                    now: widget.now,
                    barHeight: widget.barHeight,
                  )
                : WeekBoard(
                    barHeight: widget.barHeight,
                    key: boards.putIfAbsent(
                      i + 1,
                      GlobalKey<WeekBoardState>.new,
                    ),
                    week: i + 1,
                    viewport: viewport!,
                    style: widget.style,
                    now: widget.now,
                    onCreate: widget.onCreate,
                    onEvents: widget.onEvents,
                    onDate: widget.onDate,
                    target: target,
                    onLift: lift,
                    onCancel: interrupt,
                  ),
          ),
        ),
      ),
    );
  }
}
