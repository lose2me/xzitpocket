import 'dart:math' as math;
import 'package:flutter/widgets.dart';

/// Reserve one line per detail before measuring the subject. Give the
/// spare line to the first detail (the room) when the split is uneven.
class CourseLines {
  const CourseLines._(this.title, this.count, this._remaining);

  final int title, count, _remaining;
  int detail(int index) => (_remaining + count - 1 - index) ~/ count;

  /// In a seven-day grid the last line must fit a glyph and an ellipsis.
  /// Preserve nonlinear system scaling wherever there is enough room.
  static TextScaler scaler(BuildContext context, double width, double size) {
    final requested = MediaQuery.textScalerOf(context);
    final limit = math.max(9.0, (width - 1) / 2);
    return requested.scale(size) <= limit
        ? requested
        : requested.clamp(maxScaleFactor: limit / size);
  }

  factory CourseLines.measure(
    BuildContext context, {
    required String title,
    required TextStyle style,
    required TextScaler textScaler,
    required double width,
    required double height,
    required double titleHeight,
    required double infoHeight,
    required int details,
    double gap = 0,
  }) {
    final count = ((height - titleHeight) / (infoHeight + gap)).floor().clamp(
      0,
      details,
    );
    final maxTitle = math.max(
      1,
      ((height - count * (infoHeight + gap)) / titleHeight).floor(),
    );
    if (count == 0) return CourseLines._(maxTitle, 0, 0);
    var used = 1;
    if (maxTitle > 1) {
      final painter = TextPainter(
        text: TextSpan(
          text: title,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        maxLines: maxTitle,
        textScaler: textScaler,
        ellipsis: '…',
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: width);
      used = painter.computeLineMetrics().length.clamp(1, maxTitle);
      painter.dispose();
    }
    final lines = ((height - used * titleHeight - count * gap) / infoHeight)
        .floor();
    return CourseLines._(maxTitle, count, math.max(count, lines));
  }
}
