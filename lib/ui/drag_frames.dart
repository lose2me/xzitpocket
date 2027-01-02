import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show BuildContext, View;

/// A batched Android move can arrive too late to request the next vsync.
/// Keep one frame in reserve on low-refresh displays while dragging.
final class DragFrames {
  bool _pending = false;

  void request(BuildContext context, PointerEvent event) {
    if (_pending ||
        defaultTargetPlatform != TargetPlatform.android ||
        event.kind != PointerDeviceKind.touch ||
        View.of(context).display.refreshRate >= 90) {
      return;
    }
    _pending = true;
    SchedulerBinding.instance.scheduleFrameCallback(_reserve);
  }

  void _reserve(Duration _) {
    _pending = false;
    SchedulerBinding.instance.scheduleFrame();
  }
}
