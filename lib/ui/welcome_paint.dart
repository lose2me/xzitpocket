import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';

class ContinueArrow extends CustomPainter {
  const ContinueArrow();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // A cool top edge keeps the glass visible over the white end of the field.
    canvas.drawCircle(
      c,
      c.dx - 1,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [Color(0x1b09081f), Color(0x0309081f)],
        ),
    );
    final ink = Paint()
      ..strokeWidth = 2.7
      ..color = const Color(0xff6b5a42)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(c - const Offset(19, 0), c + const Offset(19, 0), ink);
    canvas.drawPath(
      Path()
        ..moveTo(c.dx + 6, c.dy - 13)
        ..lineTo(c.dx + 19, c.dy)
        ..lineTo(c.dx + 6, c.dy + 13),
      ink,
    );
    canvas.drawCircle(
      c,
      c.dx - 1.1,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height),
          [
            const Color(0xffffffff),
            const Color(0x42ffffff),
            const Color(0xffffffff),
          ],
          [.15, .67, .86],
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(ContinueArrow old) => false;
}
