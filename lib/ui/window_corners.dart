import 'package:flutter/widgets.dart';
import 'package:nexio_ui/nexio_ui.dart' show NexioPageSlide;

/// Only moving pages need this metric. Physical left and right do not swap
/// with the language, and a multi-window inset can be square on just one side.
class WindowCorners extends InheritedWidget {
  const WindowCorners({super.key, required this.corners, required super.child});

  final BorderRadius corners;

  static BorderRadius of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WindowCorners>()?.corners ??
      NexioPageSlide.defaultCorners;

  static BorderRadius fromPixels(List<int>? px, double scale) {
    if (px == null) return NexioPageSlide.defaultCorners;
    Radius radius(int i) => Radius.circular(px[i] / scale);
    return BorderRadius.only(
      topLeft: radius(0),
      topRight: radius(1),
      bottomRight: radius(2),
      bottomLeft: radius(3),
    );
  }

  @override
  bool updateShouldNotify(WindowCorners oldWidget) =>
      oldWidget.corners != corners;
}
