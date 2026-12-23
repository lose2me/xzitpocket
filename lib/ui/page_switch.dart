import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/widgets.dart';

/// The header selects a page immediately. For a distant destination,
/// paint it in the adjacent slot for one slide, then move the controller to
/// its real position. No unrelated pages are built or announced in between.
class HorizontalPageSwitch extends StatefulWidget {
  const HorizontalPageSwitch({
    super.key,
    required this.index,
    required this.count,
    required this.onChanged,
    required this.builder,
    this.pageKey,
    this.onSettled,
    this.allowPinch = false,
  }) : assert(index >= 0 && index < count);

  final int index, count;
  final ValueChanged<int> onChanged;
  final IndexedWidgetBuilder builder;
  final Key? pageKey;
  final ValueChanged<int>? onSettled;
  final bool allowPinch;

  @override
  State<HorizontalPageSwitch> createState() => _HorizontalPageSwitchState();
}

class _Turn {
  const _Turn(this.slot, this.destination);
  final int slot, destination;
}

class _HorizontalPageSwitchState extends State<HorizontalPageSwitch> {
  late final pager = PageController(initialPage: visible, keepPage: false);
  late int visible = widget.index;
  final pointers = <int>{};
  _Turn? turn;

  @override
  void didUpdateWidget(HorizontalPageSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index && oldWidget.count == widget.count) {
      return;
    }
    if (turn == null && visible == widget.index) return;
    final target = widget.index;
    final delta = target - visible;
    final animate =
        delta != 0 &&
        visible < widget.count &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final next = _Turn(animate ? visible + delta.sign : target, target);
    turn = next;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || next != turn || !pager.hasClients) return;
      if (animate) {
        await pager.animateToPage(
          next.slot,
          duration: const Duration(milliseconds: 310),
          curve: Curves.easeOutCubic,
        );
        if (!mounted || next != turn || !pager.hasClients) return;
      }
      land(next.destination);
    });
  }

  void land(int index) {
    setState(() {
      visible = index;
      turn = null;
    });
    if (pager.page != index.toDouble()) pager.jumpToPage(index);
    if (index != widget.index) widget.onChanged(index);
    widget.onSettled?.call(index);
  }

  void press(PointerDownEvent event) {
    // A touch interrupts animateTo. Release the temporary slot before
    // allowing a new gesture to page or interact with its contents.
    final flight = turn;
    if (flight != null && pager.hasClients) {
      final index = pager.page?.round() ?? visible;
      land(
        index == flight.slot
            ? flight.destination
            : index.clamp(0, widget.count - 1),
      );
    }
    if (widget.allowPinch &&
        pointers.add(event.pointer) &&
        pointers.length == 2) {
      setState(() {});
    }
  }

  void release(PointerEvent event) {
    if (pointers.remove(event.pointer) && pointers.length == 1) setState(() {});
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flight = turn;
    return Listener(
      onPointerDown: press,
      onPointerUp: release,
      onPointerCancel: release,
      child: PageView.custom(
        key: widget.pageKey,
        controller: pager,
        dragStartBehavior: DragStartBehavior.down,
        physics: pointers.length > 1
            ? const NeverScrollableScrollPhysics()
            : null,
        onPageChanged: (index) {
          visible = index;
          if (turn == null && index != widget.index) widget.onChanged(index);
        },
        childrenDelegate: _EqualWidthPages((context, slot) {
          final index = flight != null && flight.slot == slot
              ? flight.destination
              : slot;
          return widget.builder(context, index);
        }, childCount: widget.count),
      ),
    );
  }
}

/// Each page has the same width. Using the trailing edge directly avoids
/// subtracting two large, nearly equal offsets on fractional split screens.
class _EqualWidthPages extends SliverChildBuilderDelegate {
  const _EqualWidthPages(super.builder, {required int super.childCount});
  @override
  double estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => trailingScrollOffset / (lastIndex + 1) * childCount!;
}
