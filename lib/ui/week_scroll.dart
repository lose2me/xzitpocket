import 'dart:math' as math;

import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'chrome.dart';
import 'kit.dart';

/// Two adjacent pages can be mounted at once. They have separate scroll
/// controllers and share the last position chosen by the user.
class WeekViewport {
  WeekViewport(this.schedule, this.timeline, this.scale);
  final Schedule schedule;
  final bool timeline;
  final double scale;
  Occurrence? copied;
  double? _focus;
  GridAxis? _lastAxis;
}

class WeekScrollController extends ScrollController {
  WeekScrollController(this.view, {required int initialMinute})
    : super(keepScrollOffset: false) {
    view._focus ??= view.timeline ? initialMinute * view.scale / 60 : 0;
    addListener(_remember);
  }

  final WeekViewport view;
  late GridAxis axis;
  late double header;

  // A grid is anchored under the weekday labels. The timeline is centered
  // on a clock time even when the height of the window changes.
  double _pivot(double height) =>
      view.timeline ? math.max(12, height / 2 - header) : 0;

  void _remember() {
    if (!position.hasContentDimensions || position.outOfRange) return;
    view._focus = position.pixels + _pivot(position.viewportDimension);
    view._lastAxis = axis;
  }

  double _placement(double height) {
    final previous = view._lastAxis;
    final focus = view._focus!;
    if (view.timeline) return focus - _pivot(height);
    if (previous == null || axis.row == previous.row) return focus;
    // Only the lessons change height. Keep the space under the dates fixed.
    const gap = WeekScrollView.weekdayGap;
    if (focus <= gap) return focus;
    return gap + axis.reflowOffset(previous, focus - gap);
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _WeekPosition(
    this,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

/// Apply the saved position before the first paint after a resize. A
/// post-frame jump would show a different lesson for one frame.
class _WeekPosition extends ScrollPositionWithSingleContext {
  _WeekPosition(
    this.owner, {
    required super.physics,
    required super.context,
    super.oldPosition,
  }) : super(keepScrollOffset: false);
  final WeekScrollController owner;
  (double, double, double, double)? _metrics;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final next = (
      viewportDimension,
      maxScrollExtent,
      owner.axis.row,
      owner.header,
    );
    if (_metrics != next) {
      _metrics = next;
      correctPixels(
        owner
            ._placement(viewportDimension)
            .clamp(minScrollExtent, maxScrollExtent),
      );
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
