import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Keep floating controls clear of both touch gestures and system buttons.
double floatingBarBottom(EdgeInsets safeArea) =>
    math.max(22, safeArea.bottom + 2);

/// Only physical obstructions or half-open folds divide the content. Camera
/// cutouts and the system taskbar are handled by SafeArea.
Rect? verticalHinge(BuildContext context) {
  final media = MediaQuery.of(context);
  return DisplayFeatureSubScreen.avoidBounds(media)
      .where(
        (r) =>
            r.height >= media.size.height * .95 &&
            r.left >= 280 &&
            media.size.width - r.right >= 280,
      )
      .firstOrNull;
}

/// Non-splittable pages stay on the larger panel. Using the same wrapper on
/// flat screens keeps focus and scroll state intact when a device is folded.
Widget singlePanel(BuildContext context, Widget child, {bool enabled = true}) {
  final media = MediaQuery.of(context);
  final size = media.size;
  final bounds = Offset.zero & size;
  final avoid = enabled
      ? DisplayFeatureSubScreen.avoidBounds(media)
      : const <Rect>[];
  final panel = DisplayFeatureSubScreen.subScreensInBounds(bounds, avoid)
      .fold<Rect>(
        Rect.zero,
        (big, r) => r.width * r.height > big.width * big.height ? r : big,
      );
  final padding = panel.isEmpty
      ? EdgeInsets.zero
      : EdgeInsets.fromLTRB(
          panel.left,
          panel.top,
          size.width - panel.right,
          size.height - panel.bottom,
        );
  return Padding(
    padding: padding,
    child: MediaQuery(
      data: padding == EdgeInsets.zero
          ? media
          : media.removeDisplayFeatures(panel).copyWith(size: panel.size),
      child: child,
    ),
  );
}
