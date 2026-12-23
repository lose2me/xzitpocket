import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../domain/grid.dart';
import 'slot_surface.dart';
import 'kit.dart';

/// One movable selection for the section grid and both timelines.
/// All coordinates are in the scroll content's coordinate space.
class PendingCard extends StatefulWidget {
  const PendingCard({
    super.key,
    required this.axis,
    required this.slot,
    required this.left,
    required this.width,
    required this.style,
    required this.onResize,
    required this.onCreate,
  });

  final GridAxis axis;
  final Slot? slot;
  final double left, width;
  final Json style;
  final ValueChanged<Slot> onResize, onCreate;

  @override
  State<PendingCard> createState() => _PendingCardState();
}

class _PendingCardState extends State<PendingCard> {
  Rect? last;
  Slot? base, previous;
  double down = 0;

  @override
  void didUpdateWidget(PendingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slot?.date != widget.slot?.date ||
        oldWidget.axis.timeline != widget.axis.timeline) {
      base = previous = null;
    }
  }

  void drag(DragUpdateDetails event) {
    final original = base;
    if (original == null || widget.slot == null) return;
    final next = widget.axis.stretch(original, event.globalPosition.dy - down);
    if (next == previous) return;
    previous = next;
    if (context.read.prefs.flag('haptic', true)) {
      HapticFeedback.selectionClick();
    }
    widget.onResize(next);
  }

  @override
  Widget build(BuildContext context) {
    final slot = widget.slot;
    if (slot != null) {
      final top = widget.axis.topOf(slot);
      final height = widget.axis.bottomOf(slot) - top;
      // Very short lessons still need a usable tap target at low zoom.
      final visible = math.max(24.0, height);
      last = Rect.fromLTWH(
        widget.left,
        (top - (visible - height) / 2).clamp(
          0.0,
          math.max(0.0, widget.axis.height - visible),
        ),
        widget.width,
        visible,
      );
    }
    final box = last;
    if (box == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    final animate = !MediaQuery.disableAnimationsOf(context);
    final label = slot == null
        ? ''
        : '${context.tr('添加课程')} ${context.timeSpan(slot.range!)}';
    return AnimatedPositioned.fromRect(
      rect: box,
      duration: animate ? const Duration(milliseconds: 320) : Duration.zero,
      curve: base == null ? SlotCurve.move : SlotCurve.snap,
      child: IgnorePointer(
        ignoring: slot == null,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: slot == null ? 0 : 1),
          duration: animate ? const Duration(milliseconds: 240) : Duration.zero,
          curve: Curves.easeOutCubic,
          onEnd: () {
            if (widget.slot == null && mounted) setState(() => last = null);
          },
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.scale(
              scale: slot == null ? 1 : .92 + .08 * value,
              child: child,
            ),
          ),
          // After the drag has won the arena, Flutter can deliver dragEnd
          // for a cancelled pointer. Discard it before the recognizer fires.
          child: Listener(
            onPointerCancel: (_) => base = previous = null,
            child: GestureDetector(
              key: const ValueKey('pending-slot'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onVerticalDragStart: (d) {
                down = d.globalPosition.dy;
                base = previous = widget.slot;
              },
              onVerticalDragUpdate: drag,
              onVerticalDragEnd: (_) {
                // A pointer may finish before the last resize has been rebuilt.
                final value = previous;
                base = previous = null;
                if (value != null && widget.slot != null) {
                  widget.onCreate(value);
                }
              },
              onVerticalDragCancel: () => base = previous = null,
              child: NexioPress(
                label: label,
                onTap: () {
                  if (widget.slot case final next?) widget.onCreate(next);
                },
                child: SlotSurface(widget.style),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
