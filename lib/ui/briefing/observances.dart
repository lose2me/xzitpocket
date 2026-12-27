part of 'art.dart';

extension _Observances on _Illustration {
  void drawObservanceMotif(
    DayMotif decor,
    Offset c,
    double r,
    _Palette p,
    _Motion m,
  ) {
    switch (decor) {
      case DayMotif.laborDay:
        drawLaborDay(c, r, p, m);
      case DayMotif.treePlantingDay:
        drawTreePlanting(c, r, p, m);
      case DayMotif.youthDay:
        drawYouthDay(c, r, p, m);
      case DayMotif.childrensDay:
        drawChildrensDay(c, r, p, m);
      case DayMotif.teachersDay:
        drawTeachersDay(c, r, p, m);
      case DayMotif.christmas:
        drawChristmas(c, r, p, m);
      case DayMotif.valentinesDay:
        drawValentines(c, r, p, m);
      case DayMotif.aprilFoolsDay:
        drawAprilFools(c, r, p, m);
      case DayMotif.mothersDay:
        drawMothersDay(c, r, p, m);
      case DayMotif.fathersDay:
        drawFathersDay(c, r, p, m);
      case DayMotif.qixi:
        drawQixi(c, r, p, m);
      case DayMotif.xiaonian:
        drawXiaonian(c, r, p, m);
      case DayMotif.longtaitou:
        drawLongtaitou(c, r, p, m);
      case DayMotif.doubleEleven:
        drawDoubleEleven(c, r, p, m);
      case DayMotif.halloween:
        drawHalloween(c, r, p, m);
      case DayMotif.womensDay:
        drawWomensDay(c, r, p, m);
      case DayMotif.nursesDay:
        drawNursesDay(c, r, p, m);
      case DayMotif.cpcFoundingDay:
        drawCpcFounding(c, r, p, m);
      case DayMotif.armyDay:
        drawArmyDay(c, r, p, m);
      case DayMotif.fireSafetyDay:
        drawFireSafety(c, r, p, m);
      case DayMotif.martyrsDay:
        drawMartyrs(c, r, p, m);
      case DayMotif.nationalMemorialDay:
        drawMemorialCandle(c, r, p, m);
      case DayMotif.worldBookDay:
        drawBookStack(c, r, p, m);
      case DayMotif.museumDay:
        drawMuseum(c, r, p, m);
      case DayMotif.zhongyuan:
        drawWaterLantern(c, r, p, m);
      case DayMotif.hanyi:
        drawRobe(c, r, p, m);
      case DayMotif.xiayuan:
        drawSkyLantern(c, r, p, m);
      case DayMotif.shangsi:
        drawWillow(c, r, p, m);
      case DayMotif.hanshi:
        drawQingtuan(c, r, p, m);
      case DayMotif.thanksgiving:
        drawPumpkin(c, r, p, m);
      default:
        return;
    }
  }

  void drawLaborDay(Offset c, double r, _Palette p, _Motion m) {
    final center = c + Offset(0.0, -r * 0.14);
    final gear = p.accent;
    final teeth = Path();
    for (var i = 0; i < 8; i++) {
      final a = (i * 45.0 + m.spin / 8.0) * pi / 180.0;
      final ax = cos(a);
      final ay = sin(a);
      for (final (k, (radial, tangent)) in const [
        (0.46, -0.13),
        (0.73, -0.1),
        (0.73, 0.1),
        (0.46, 0.13),
      ].indexed) {
        final x = center.dx + (ax * radial - ay * tangent) * r;
        final y = center.dy + (ay * radial + ax * tangent) * r;
        if (k == 0) {
          teeth.moveTo(x, y);
        } else {
          teeth.lineTo(x, y);
        }
      }
      teeth.close();
    }
    canvas.drawPath(
      teeth,
      gradient(
        matteBrush(
          gear,
          Offset(center.dx - r * 0.75, center.dy - r * 0.75),
          Size(r * 1.5, r * 1.5),
          shade: 0.14,
        ),
      ),
    );
    drawMatteCircle(center, r * 0.58, gear, shade: 0.14);
    canvas.drawCircle(
      center,
      r * 0.36,
      stroke(gear.mixWith(_black, 0.25).withValues(alpha: 0.38), r * 0.04),
    );
    canvas.drawCircle(
      center,
      r * 0.15,
      stroke(gear.mixWith(_black, 0.3).withValues(alpha: 0.5), r * 0.05),
    );
    final leaf = p.accent2;
    final vein = leaf.mixWith(_black, 0.25).withValues(alpha: 0.4);
    drawLeaf(
      c + Offset(-r * 0.08, r * 0.95),
      r * 0.6,
      leaf,
      -56.0,
      widthRatio: 0.34,
      vein: vein,
      sideVeins: 0,
    );
    drawLeaf(
      c + Offset(r * 0.08, r * 0.95),
      r * 0.6,
      leaf.mixWith(_white, 0.14),
      56.0,
      widthRatio: 0.34,
      vein: vein,
      sideVeins: 0,
    );
    drawLeaf(
      c + Offset(-r * 0.42, r * 0.98),
      r * 0.4,
      leaf.mixWith(_white, 0.1),
      -80.0,
      widthRatio: 0.34,
      vein: vein,
      sideVeins: 0,
    );
    drawLeaf(
      c + Offset(r * 0.42, r * 0.98),
      r * 0.4,
      leaf,
      80.0,
      widthRatio: 0.34,
      vein: vein,
      sideVeins: 0,
    );
  }

  void drawTreePlanting(Offset c, double r, _Palette p, _Motion m) {
    drawMatteOval(
      Offset(c.dx - r * 0.78, c.dy + r * 0.6),
      Size(r * 1.56, r * 0.34),
      p.accent2,
      shade: 0.16,
    );
    final trunk = p.accent2.mixWith(_black, 0.28);
    canvas.drawLine(
      Offset(c.dx, c.dy + r * 0.72),
      Offset(c.dx, c.dy - r * 0.12),
      stroke(trunk, r * 0.1, cap: StrokeCap.round),
    );
    drawMatteCircle(
      Offset(c.dx - r * 0.38, c.dy - r * 0.16),
      r * 0.34,
      p.accent.mixWith(_black, 0.1),
    );
    drawMatteCircle(
      Offset(c.dx + r * 0.38, c.dy - r * 0.14),
      r * 0.32,
      p.accent.mixWith(_white, 0.12),
    );
    drawMatteCircle(Offset(c.dx, c.dy - r * 0.5), r * 0.44, p.accent);
    final line = p.accent.mixWith(_black, 0.3).withValues(alpha: 0.32);
    canvas.drawLine(
      Offset(c.dx - r * 0.16, c.dy - r * 0.52),
      Offset(c.dx - r * 0.04, c.dy - r * 0.34),
      stroke(line, r * 0.035, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.18, c.dy - r * 0.46),
      Offset(c.dx + r * 0.1, c.dy - r * 0.3),
      stroke(line, r * 0.035, cap: StrokeCap.round),
    );
    final local = m.progress;
    final alpha = loopEnvelope(local);
    if (alpha > 0.01) {
      drawLeaf(
        Offset(
          c.dx + r * 0.88 - local * r * 0.26,
          c.dy - r * 0.78 + local * r * 0.86,
        ),
        r * 0.24,
        p.accent.mixWith(_white, 0.2).withValues(alpha: alpha),
        25.0 + local * 220.0,
        widthRatio: 0.5,
      );
    }
  }

  void drawYouthDay(Offset c, double r, _Palette p, _Motion m) {
    final handle = p.accent2;
    final bar = Offset(c.dx - r * 0.13, c.dy + r * 0.1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bar & Size(r * 0.26, r * 0.85),
        Radius.circular(r * 0.07),
      ),
      gradient(matteBrush(handle, bar, Size(r * 0.26, r * 0.85))),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.32, c.dy - r * 0.04) & Size(r * 0.64, r * 0.17),
        Radius.circular(r * 0.06),
      ),
      fill(handle.mixWith(_black, 0.16)),
    );
    drawFlame(
      Offset(c.dx, c.dy - r * 0.06),
      r * 0.58 * (1.0 + 0.05 * m.sway2),
      p.accent,
    );
    drawStar(
      c + Offset(r * 0.62, -r * 0.56),
      r * 0.17 * (1.0 + 0.12 * m.breath),
      p.accent2,
    );
  }

  void drawChildrensDay(Offset c, double r, _Palette p, _Motion m) {
    final pivot = c + Offset(0.0, -r * 0.16);
    canvas.drawLine(
      pivot,
      Offset(pivot.dx, c.dy + r * 0.95),
      stroke(p.accent.mixWith(_black, 0.22), r * 0.06, cap: StrokeCap.round),
    );
    {
      turn(m.spin, pivot);

      for (var i = 0; i < 4; i++) {
        {
          turn(i * 90.0, pivot);

          final blade = Path()
            ..moveTo(pivot.dx, pivot.dy)
            ..lineTo(pivot.dx + r * 0.66, pivot.dy - r * 0.66)
            ..cubicTo(
              pivot.dx + r * 0.26,
              pivot.dy - r * 0.6,
              pivot.dx + r * 0.08,
              pivot.dy - r * 0.28,
              pivot.dx,
              pivot.dy,
            )
            ..close();
          canvas.drawPath(blade, fill((i % 2 == 0 ? p.accent : p.accent2)));
          canvas.restore();
        }
      }
      canvas.restore();
    }
    canvas.drawCircle(pivot, r * 0.07, fill(p.accent.mixWith(_black, 0.32)));
  }

  void drawTeachersDay(Offset c, double r, _Palette p, _Motion m) {
    final book = c + Offset(-r * 0.1, r * 0.22);
    final halfW = r * 0.7;
    final top = r * 0.42;
    final left = Path()
      ..moveTo(book.dx, book.dy + top)
      ..lineTo(book.dx - halfW, book.dy + top * 0.62)
      ..lineTo(book.dx - halfW, book.dy - top * 0.5)
      ..lineTo(book.dx, book.dy - top * 0.12)
      ..close();
    final right = Path()
      ..moveTo(book.dx, book.dy + top)
      ..lineTo(book.dx + halfW, book.dy + top * 0.62)
      ..lineTo(book.dx + halfW, book.dy - top * 0.5)
      ..lineTo(book.dx, book.dy - top * 0.12)
      ..close();
    canvas.drawPath(
      left,
      gradient(
        matteBrush(
          p.accent,
          Offset(book.dx - halfW, book.dy - top),
          Size(halfW, top * 1.5),
        ),
      ),
    );
    canvas.drawPath(
      right,
      gradient(
        matteBrush(
          p.accent.mixWith(_white, 0.12),
          Offset(book.dx, book.dy - top),
          Size(halfW, top * 1.5),
        ),
      ),
    );
    final spine = p.accent.mixWith(_black, 0.3).withValues(alpha: 0.45);
    canvas.drawLine(
      Offset(book.dx, book.dy - top * 0.12),
      Offset(book.dx, book.dy + top),
      stroke(spine, r * 0.035),
    );
    final line = p.accent.mixWith(_black, 0.3).withValues(alpha: 0.3);
    for (var i = 1; i <= 3; i++) {
      final y = book.dy - top * 0.22 + i * top * 0.28;
      canvas.drawLine(
        Offset(book.dx - halfW * 0.82, y - top * 0.1),
        Offset(book.dx - halfW * 0.16, y + top * 0.08),
        stroke(line, r * 0.03, cap: StrokeCap.round),
      );
      canvas.drawLine(
        Offset(book.dx + halfW * 0.16, y + top * 0.08),
        Offset(book.dx + halfW * 0.82, y - top * 0.1),
        stroke(line, r * 0.03, cap: StrokeCap.round),
      );
    }
    final pencil = c + Offset(r * 0.5, -r * 0.6);
    {
      turn(34.0 + m.sway * 2.0, pencil);

      final body = Offset(pencil.dx - r * 0.09, pencil.dy - r * 0.45);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          body & Size(r * 0.18, r * 0.7),
          Radius.circular(r * 0.04),
        ),
        gradient(matteBrush(p.accent2, body, Size(r * 0.18, r * 0.7))),
      );
      final tip = Path()
        ..moveTo(pencil.dx - r * 0.09, pencil.dy + r * 0.25)
        ..lineTo(pencil.dx + r * 0.09, pencil.dy + r * 0.25)
        ..lineTo(pencil.dx, pencil.dy + r * 0.48)
        ..close();
      canvas.drawPath(tip, fill(p.accent2.mixWith(_black, 0.28)));
      canvas.restore();
    }
  }

  void drawChristmas(Offset c, double r, _Palette p, _Motion m) {
    final tree = p.accent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.1, c.dy + r * 0.55) & Size(r * 0.2, r * 0.36),
        Radius.circular(r * 0.04),
      ),
      fill(p.accent2.mixWith(_black, 0.35)),
    );
    final tiers = const [
      (0.78, 0.58, 0.5),
      (0.6, 0.2, 0.46),
      (0.42, -0.18, 0.42),
    ];
    for (final (i, (halfW, baseY, h)) in tiers.indexed) {
      final path = Path()
        ..moveTo(c.dx, c.dy + (baseY - h) * r)
        ..lineTo(c.dx + halfW * r, c.dy + baseY * r)
        ..lineTo(c.dx - halfW * r, c.dy + baseY * r)
        ..close();
      final tone = tree.mixWith((i % 2 == 0 ? _black : _white), 0.07);
      canvas.drawPath(
        path,
        gradient(
          matteBrush(
            tone,
            Offset(c.dx - halfW * r, c.dy + (baseY - h) * r),
            Size(halfW * 2.0 * r, h * r),
          ),
        ),
      );
    }
    drawStar(
      c + Offset(0.0, -r * 0.8),
      r * 0.17 * (1.0 + 0.1 * m.breath),
      p.accent2,
    );
    final dots = const [
      (-0.3, 0.34),
      (0.26, 0.4),
      (-0.14, -0.02),
      (0.14, -0.3),
      (-0.06, 0.52),
    ];
    for (final (i, (dx, dy)) in dots.indexed) {
      final a = 0.72 + 0.28 * sin((m.progress + i * 0.2) * 2.0 * pi);
      canvas.drawCircle(
        Offset(c.dx + dx * r, c.dy + dy * r),
        r * 0.065,
        fill(p.accent2.withValues(alpha: a)),
      );
    }
  }

  void drawValentines(Offset c, double r, _Palette p, _Motion m) {
    final beat = 1.0 + 0.05 * m.sway2;
    drawHeart(c + Offset(0.0, r * 0.1), r * 0.78 * beat, p.accent);
    drawHeart(
      c + Offset(-r * 0.74, -r * 0.5),
      r * 0.2,
      p.accent2.withValues(alpha: 0.85),
    );
    drawHeart(
      c + Offset(r * 0.72, r * 0.56),
      r * 0.16,
      p.accent2.withValues(alpha: 0.7),
    );
  }

  void drawAprilFools(Offset c, double r, _Palette p, _Motion m) {
    final hat = p.accent;
    final path = Path()
      ..moveTo(c.dx - r * 0.55, c.dy + r * 0.42)
      ..cubicTo(
        c.dx - r * 0.8,
        c.dy - r * 0.05,
        c.dx - r * 0.6,
        c.dy - r * 0.5,
        c.dx - r * 0.88,
        c.dy - r * 0.72,
      )
      ..cubicTo(
        c.dx - r * 0.4,
        c.dy - r * 0.78,
        c.dx - r * 0.12,
        c.dy - r * 0.4,
        c.dx,
        c.dy - r * 0.08,
      )
      ..cubicTo(
        c.dx + r * 0.12,
        c.dy - r * 0.4,
        c.dx + r * 0.4,
        c.dy - r * 0.78,
        c.dx + r * 0.88,
        c.dy - r * 0.72,
      )
      ..cubicTo(
        c.dx + r * 0.6,
        c.dy - r * 0.5,
        c.dx + r * 0.8,
        c.dy - r * 0.05,
        c.dx + r * 0.55,
        c.dy + r * 0.42,
      )
      ..close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          hat,
          Offset(c.dx - r * 0.9, c.dy - r * 0.8),
          Size(r * 1.8, r * 1.25),
        ),
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.66, c.dy + r * 0.34) & Size(r * 1.32, r * 0.2),
        Radius.circular(r * 0.08),
      ),
      fill(hat.mixWith(_black, 0.2)),
    );
    canvas.drawCircle(
      Offset(c.dx - r * 0.88, c.dy - r * 0.7),
      r * 0.1,
      fill(p.accent2),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.88, c.dy - r * 0.7),
      r * 0.1,
      fill(p.accent2),
    );
    final confetti = const [
      (-0.72, -0.12, 0.0),
      (0.74, 0.12, 0.33),
      (-0.42, 0.78, 0.66),
      (0.52, 0.8, 0.5),
    ];
    for (final (dx, dy, offset) in confetti) {
      final local = (m.progress + offset) % 1.0;
      final alpha = loopEnvelope(local);
      if (alpha > 0.01) {
        final at = Offset(c.dx + dx * r, c.dy + dy * r);
        {
          turn(local * 360.0, at);

          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Offset(at.dx - r * 0.09, at.dy - r * 0.05) &
                  Size(r * 0.18, r * 0.1),
              Radius.circular(r * 0.02),
            ),
            fill(p.accent2.withValues(alpha: alpha)),
          );
          canvas.restore();
        }
      }
    }
  }

  void drawMothersDay(Offset c, double r, _Palette p, _Motion m) {
    final stem = p.accent2;
    final vein = stem.mixWith(_black, 0.25).withValues(alpha: 0.4);
    {
      turn(m.sway * 3.0, Offset(c.dx, c.dy + r * 0.95));

      canvas.drawLine(
        Offset(c.dx, c.dy + r * 0.95),
        Offset(c.dx, c.dy - r * 0.15),
        stroke(stem, r * 0.06, cap: StrokeCap.round),
      );
      drawLeaf(
        Offset(c.dx, c.dy + r * 0.62),
        r * 0.5,
        stem,
        -52.0,
        widthRatio: 0.3,
        vein: vein,
        sideVeins: 1,
      );
      drawLeaf(
        Offset(c.dx, c.dy + r * 0.44),
        r * 0.46,
        stem.mixWith(_white, 0.15),
        52.0,
        widthRatio: 0.3,
        vein: vein,
        sideVeins: 1,
      );
      final head = Offset(c.dx, c.dy - r * 0.4);
      final petal = p.accent;
      for (var ring = 0; ring < 2; ring++) {
        final ringR = r * (0.3 - ring * 0.11);
        final count = 8 - ring * 3;
        for (var i = 0; i < count; i++) {
          final a = (i.toDouble() / count) * 2.0 * pi + ring * 0.4;
          canvas.drawCircle(
            Offset(head.dx + cos(a) * ringR, head.dy + sin(a) * ringR),
            r * 0.15,
            fill((ring == 0 ? petal : petal.mixWith(_white, 0.22))),
          );
        }
      }
      canvas.drawCircle(head, r * 0.1, fill(petal.mixWith(_black, 0.14)));
      canvas.restore();
    }
  }

  void drawFathersDay(Offset c, double r, _Palette p, _Motion m) {
    final tie = p.accent;
    final collar = p.accent2;
    final left = Path()
      ..moveTo(c.dx - r * 0.76, c.dy - r * 0.86)
      ..lineTo(c.dx - r * 0.05, c.dy - r * 0.42)
      ..lineTo(c.dx - r * 0.5, c.dy - r * 0.2)
      ..close();
    final right = Path()
      ..moveTo(c.dx + r * 0.76, c.dy - r * 0.86)
      ..lineTo(c.dx + r * 0.05, c.dy - r * 0.42)
      ..lineTo(c.dx + r * 0.5, c.dy - r * 0.2)
      ..close();
    canvas.drawPath(
      left,
      gradient(
        matteBrush(
          collar,
          Offset(c.dx - r * 0.76, c.dy - r * 0.86),
          Size(r * 0.7, r * 0.66),
        ),
      ),
    );
    canvas.drawPath(
      right,
      gradient(
        matteBrush(
          collar.mixWith(_black, 0.08),
          Offset(c.dx + r * 0.05, c.dy - r * 0.86),
          Size(r * 0.7, r * 0.66),
        ),
      ),
    );
    final knot = Offset(c.dx, c.dy - r * 0.28);
    {
      turn(m.sway * 2.5, knot);

      final blade = Path()
        ..moveTo(c.dx - r * 0.11, c.dy - r * 0.14)
        ..lineTo(c.dx + r * 0.11, c.dy - r * 0.14)
        ..lineTo(c.dx + r * 0.27, c.dy + r * 0.68)
        ..lineTo(c.dx, c.dy + r * 0.95)
        ..lineTo(c.dx - r * 0.27, c.dy + r * 0.68)
        ..close();
      canvas.drawPath(
        blade,
        gradient(
          matteBrush(
            tie,
            Offset(c.dx - r * 0.27, c.dy - r * 0.14),
            Size(r * 0.54, r * 1.1),
          ),
        ),
      );
      final stripe = tie.mixWith(_white, 0.35).withValues(alpha: 0.38);
      for (var i = 0; i < 3; i++) {
        final y = c.dy + r * (0.1 + i * 0.22);
        canvas.drawLine(
          Offset(c.dx - r * 0.15, y),
          Offset(c.dx + r * 0.15, y - r * 0.08),
          stroke(stripe, r * 0.03, cap: StrokeCap.round),
        );
      }
      canvas.restore();
    }
    final knotPath = Path()
      ..moveTo(c.dx - r * 0.17, c.dy - r * 0.42)
      ..lineTo(c.dx + r * 0.17, c.dy - r * 0.42)
      ..lineTo(c.dx + r * 0.11, c.dy - r * 0.14)
      ..lineTo(c.dx - r * 0.11, c.dy - r * 0.14)
      ..close();
    canvas.drawPath(knotPath, fill(tie.mixWith(_black, 0.14)));
  }

  void drawQixi(Offset c, double r, _Palette p, _Motion m) {
    drawMatteCircle(c + Offset(r * 0.52, -r * 0.56), r * 0.26, p.accent2);
    drawSparkle(
      c + Offset(-r * 0.62, -r * 0.62),
      r * 0.12 * (0.8 + 0.4 * m.breath),
      p.accent2,
    );
    drawSparkle(
      c + Offset(r * 0.08, -r * 0.82),
      r * 0.09 * (0.8 + 0.4 * (1.0 - m.breath)),
      p.accent2,
    );
    final drift = m.sway * r * 0.05;
    drawMagpie(
      c + Offset(-r * 0.3, r * 0.08 + drift),
      r * 0.62,
      p.accent,
      p.accent2,
      false,
    );
    drawMagpie(
      c + Offset(r * 0.32, r * 0.64 - drift),
      r * 0.52,
      p.accent.mixWith(_white, 0.16),
      p.accent2,
      true,
    );
  }

  void drawMagpie(Offset g, double s, Color body, Color belly, bool flip) {
    final dir = (flip ? -1.0 : 1.0);
    final tail = Path()
      ..moveTo(g.dx - dir * s * 0.34, g.dy - s * 0.06)
      ..lineTo(g.dx - dir * s * 1.0, g.dy + s * 0.22)
      ..lineTo(g.dx - dir * s * 0.42, g.dy + s * 0.2)
      ..close();
    canvas.drawPath(tail, fill(body.mixWith(_black, 0.2)));
    drawMatteOval(
      Offset(g.dx - s * 0.5, g.dy - s * 0.3),
      Size(s, s * 0.6),
      body,
    );
    drawMatteOval(
      Offset(g.dx - s * 0.26, g.dy - s * 0.04),
      Size(s * 0.62, s * 0.32),
      belly,
    );
    drawMatteCircle(
      Offset(g.dx + dir * s * 0.42, g.dy - s * 0.24),
      s * 0.24,
      body,
    );
    final beak = Path()
      ..moveTo(g.dx + dir * s * 0.62, g.dy - s * 0.32)
      ..lineTo(g.dx + dir * s * 0.9, g.dy - s * 0.22)
      ..lineTo(g.dx + dir * s * 0.62, g.dy - s * 0.14)
      ..close();
    canvas.drawPath(beak, fill(body.mixWith(_black, 0.3)));
    canvas.drawCircle(
      Offset(g.dx + dir * s * 0.48, g.dy - s * 0.28),
      s * 0.04,
      fill(_black.withValues(alpha: 0.45)),
    );
  }

  void drawXiaonian(Offset c, double r, _Palette p, _Motion m) {
    final bristle = p.accent;
    {
      turn(-24.0 + m.sway * 4.0, c);

      canvas.drawLine(
        Offset(c.dx, c.dy - r * 0.9),
        Offset(c.dx, c.dy + r * 0.15),
        stroke(bristle.mixWith(_black, 0.3), r * 0.07, cap: StrokeCap.round),
      );
      final head = Path()
        ..moveTo(c.dx - r * 0.26, c.dy + r * 0.12)
        ..lineTo(c.dx + r * 0.26, c.dy + r * 0.12)
        ..lineTo(c.dx + r * 0.44, c.dy + r * 0.9)
        ..lineTo(c.dx - r * 0.44, c.dy + r * 0.9)
        ..close();
      canvas.drawPath(
        head,
        gradient(
          matteBrush(
            bristle,
            Offset(c.dx - r * 0.44, c.dy + r * 0.12),
            Size(r * 0.88, r * 0.78),
          ),
        ),
      );
      final line = bristle.mixWith(_black, 0.3).withValues(alpha: 0.32);
      for (var i = -1; i <= 1; i++) {
        canvas.drawLine(
          Offset(c.dx + i * r * 0.14, c.dy + r * 0.2),
          Offset(c.dx + i * r * 0.22, c.dy + r * 0.84),
          stroke(line, r * 0.03, cap: StrokeCap.round),
        );
      }
      canvas.restore();
    }
    final candy = p.accent2;
    final first = Offset(c.dx + r * 0.34, c.dy - r * 0.62);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        first & Size(r * 0.42, r * 0.25),
        Radius.circular(r * 0.11),
      ),
      gradient(matteBrush(candy, first, Size(r * 0.42, r * 0.25))),
    );
    final second = Offset(c.dx + r * 0.5, c.dy - r * 0.3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        second & Size(r * 0.34, r * 0.2),
        Radius.circular(r * 0.09),
      ),
      gradient(
        matteBrush(
          candy.mixWith(_white, 0.16),
          second,
          Size(r * 0.34, r * 0.2),
        ),
      ),
    );
    final sesame = candy.mixWith(_black, 0.35).withValues(alpha: 0.45);
    canvas.drawCircle(
      Offset(c.dx + r * 0.48, c.dy - r * 0.52),
      r * 0.02,
      fill(sesame),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.62, c.dy - r * 0.46),
      r * 0.02,
      fill(sesame),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.62, c.dy - r * 0.22),
      r * 0.02,
      fill(sesame),
    );
  }

  void drawLongtaitou(Offset c, double r, _Palette p, _Motion m) {
    final pivot = c + Offset(0.0, r * 0.05);
    final open = 10.0 + 7.0 * m.sway;
    final blade = p.accent;
    final ring = p.accent2;
    for (final side in const [-1.0, 1.0]) {
      {
        turn(side * open, pivot);

        final path = Path()
          ..moveTo(pivot.dx - r * 0.07, pivot.dy + r * 0.05)
          ..lineTo(pivot.dx + side * r * 0.02, pivot.dy - r * 0.9)
          ..lineTo(pivot.dx + r * 0.07, pivot.dy + r * 0.05)
          ..close();
        canvas.drawPath(
          path,
          gradient(
            matteBrush(
              blade,
              Offset(pivot.dx - r * 0.1, pivot.dy - r * 0.9),
              Size(r * 0.2, r * 0.95),
            ),
          ),
        );
        final handle = Offset(pivot.dx - side * r * 0.2, pivot.dy + r * 0.55);
        canvas.drawLine(
          pivot,
          handle,
          stroke(ring, r * 0.06, cap: StrokeCap.round),
        );
        canvas.drawCircle(handle, r * 0.17, stroke(ring, r * 0.06));
        canvas.restore();
      }
    }
    canvas.drawCircle(pivot, r * 0.05, fill(blade.mixWith(_black, 0.35)));
  }

  void drawDoubleEleven(Offset c, double r, _Palette p, _Motion m) {
    final bag = p.accent;
    canvas.drawArc(
      Offset(c.dx - r * 0.32, c.dy - r * 0.7) & Size(r * 0.64, r * 0.7),
      (180.0) * _degree,
      (180.0) * _degree,
      false,
      stroke(p.accent2, r * 0.06, cap: StrokeCap.round),
    );
    final body = Offset(c.dx - r * 0.62, c.dy - r * 0.32);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        body & Size(r * 1.24, r * 1.2),
        Radius.circular(r * 0.1),
      ),
      gradient(matteBrush(bag, body, Size(r * 1.24, r * 1.2))),
    );
    canvas.drawLine(
      Offset(c.dx - r * 0.56, c.dy - r * 0.14),
      Offset(c.dx + r * 0.56, c.dy - r * 0.14),
      stroke(
        bag.mixWith(_black, 0.25).withValues(alpha: 0.38),
        r * 0.03,
        cap: StrokeCap.round,
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.2, c.dy + r * 0.1) & Size(r * 0.4, r * 0.32),
        Radius.circular(r * 0.05),
      ),
      fill(p.accent2),
    );
    final tag = p.accent2.mixWith(_black, 0.3).withValues(alpha: 0.45);
    canvas.drawLine(
      Offset(c.dx - r * 0.1, c.dy + r * 0.21),
      Offset(c.dx + r * 0.1, c.dy + r * 0.21),
      stroke(tag, r * 0.03, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx - r * 0.1, c.dy + r * 0.31),
      Offset(c.dx + r * 0.04, c.dy + r * 0.31),
      stroke(tag, r * 0.03, cap: StrokeCap.round),
    );
    drawSparkle(
      c + Offset(-r * 0.72, -r * 0.56),
      r * 0.13 * (0.7 + 0.5 * m.breath),
      p.accent2,
    );
    drawSparkle(
      c + Offset(r * 0.74, r * 0.12),
      r * 0.1 * (0.7 + 0.5 * (1.0 - m.breath)),
      p.accent2,
    );
  }

  void drawHalloween(Offset c, double r, _Palette p, _Motion m) {
    final pumpkin = p.accent;
    final dark = p.accent2;
    drawMatteOval(
      Offset(c.dx - r * 0.82, c.dy - r * 0.5),
      Size(r * 1.64, r * 1.12),
      pumpkin.mixWith(_black, 0.08),
    );
    drawMatteOval(
      Offset(c.dx - r * 0.56, c.dy - r * 0.56),
      Size(r * 1.12, r * 1.24),
      pumpkin,
    );
    final rib = pumpkin.mixWith(_black, 0.22).withValues(alpha: 0.32);
    canvas.drawLine(
      Offset(c.dx - r * 0.28, c.dy - r * 0.5),
      Offset(c.dx - r * 0.3, c.dy + r * 0.6),
      stroke(rib, r * 0.03, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.28, c.dy - r * 0.5),
      Offset(c.dx + r * 0.3, c.dy + r * 0.6),
      stroke(rib, r * 0.03, cap: StrokeCap.round),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.09, c.dy - r * 0.8) & Size(r * 0.18, r * 0.26),
        Radius.circular(r * 0.05),
      ),
      fill(dark),
    );
    final glow = 0.82 + 0.18 * m.sway2;
    for (final dx in const [-0.32, 0.32]) {
      final eye = Path()
        ..moveTo(c.dx + dx * r - r * 0.14, c.dy - r * 0.06)
        ..lineTo(c.dx + dx * r + r * 0.14, c.dy - r * 0.06)
        ..lineTo(c.dx + dx * r, c.dy - r * 0.34)
        ..close();
      canvas.drawPath(eye, fill(dark.withValues(alpha: glow)));
    }
    final mouth = Path()
      ..moveTo(c.dx - r * 0.46, c.dy + r * 0.16)
      ..lineTo(c.dx - r * 0.28, c.dy + r * 0.28)
      ..lineTo(c.dx - r * 0.12, c.dy + r * 0.16)
      ..lineTo(c.dx + r * 0.04, c.dy + r * 0.3)
      ..lineTo(c.dx + r * 0.2, c.dy + r * 0.16)
      ..lineTo(c.dx + r * 0.36, c.dy + r * 0.28)
      ..lineTo(c.dx + r * 0.46, c.dy + r * 0.16)
      ..lineTo(c.dx + r * 0.3, c.dy + r * 0.5)
      ..lineTo(c.dx - r * 0.3, c.dy + r * 0.5)
      ..close();
    canvas.drawPath(mouth, fill(dark.withValues(alpha: glow)));
  }

  void drawWomensDay(Offset c, double r, _Palette p, _Motion m) {
    final center = c + Offset(0.0, -r * 0.3);
    final stem = p.accent2;
    final vein = stem.mixWith(_black, 0.25).withValues(alpha: 0.4);
    canvas.drawLine(
      Offset(c.dx, c.dy + r * 0.95),
      Offset(c.dx, c.dy - r * 0.3),
      stroke(stem, r * 0.055, cap: StrokeCap.round),
    );
    drawLeaf(
      Offset(c.dx, c.dy + r * 0.84),
      r * 0.42,
      stem,
      -55.0,
      widthRatio: 0.32,
      vein: vein,
      sideVeins: 1,
    );
    drawLeaf(
      Offset(c.dx, c.dy + r * 0.72),
      r * 0.38,
      stem.mixWith(_white, 0.14),
      55.0,
      widthRatio: 0.32,
      vein: vein,
      sideVeins: 1,
    );
    {
      turn(m.spin / 5.0, center);

      for (var i = 0; i < 5; i++) {
        {
          turn(i * 72.0, center);

          drawMatteOval(
            Offset(center.dx - r * 0.17, center.dy - r * 0.6),
            Size(r * 0.34, r * 0.42),
            p.accent,
            shade: 0.1,
          );
          canvas.restore();
        }
      }
      canvas.restore();
    }
    drawMatteCircle(center, r * 0.18, p.accent2, shade: 0.14);
  }

  void drawNursesDay(Offset c, double r, _Palette p, _Motion m) {
    final cap = p.accent;
    final body = Path()
      ..moveTo(c.dx - r * 0.72, c.dy + r * 0.32)
      ..lineTo(c.dx - r * 0.56, c.dy - r * 0.4)
      ..lineTo(c.dx + r * 0.56, c.dy - r * 0.4)
      ..lineTo(c.dx + r * 0.72, c.dy + r * 0.32)
      ..close();
    canvas.drawPath(
      body,
      gradient(
        matteBrush(
          cap,
          Offset(c.dx - r * 0.72, c.dy - r * 0.4),
          Size(r * 1.44, r * 0.72),
        ),
      ),
    );
    canvas.drawPath(
      body,
      stroke(
        cap.mixWith(_black, 0.25).withValues(alpha: 0.32),
        r * 0.035,
        join: StrokeJoin.round,
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.8, c.dy + r * 0.24) & Size(r * 1.6, r * 0.22),
        Radius.circular(r * 0.08),
      ),
      fill(cap.mixWith(_black, 0.14)),
    );
    final pulse = 1.0 + 0.06 * m.sway2;
    final cross = p.accent2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.085 * pulse, c.dy - r * 0.28 * pulse) &
            Size(r * 0.17 * pulse, r * 0.46 * pulse),
        Radius.circular(r * 0.03),
      ),
      fill(cross),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.23 * pulse, c.dy - r * 0.135 * pulse) &
            Size(r * 0.46 * pulse, r * 0.17 * pulse),
        Radius.circular(r * 0.03),
      ),
      fill(cross),
    );
  }

  void drawCpcFounding(Offset c, double r, _Palette p, _Motion m) {
    final flag = p.accent;
    final gold = p.accent2;
    canvas.drawLine(
      Offset(c.dx - r * 0.64, c.dy - r * 0.88),
      Offset(c.dx - r * 0.64, c.dy + r * 0.95),
      stroke(gold.mixWith(_black, 0.25), r * 0.06, cap: StrokeCap.round),
    );
    canvas.drawCircle(
      Offset(c.dx - r * 0.64, c.dy - r * 0.9),
      r * 0.07,
      fill(gold),
    );
    final wave = m.sway * r * 0.07;
    final path = Path()
      ..moveTo(c.dx - r * 0.6, c.dy - r * 0.82)
      ..cubicTo(
        c.dx - r * 0.2,
        c.dy - r * 0.9 + wave,
        c.dx + r * 0.3,
        c.dy - r * 0.74 - wave,
        c.dx + r * 0.84,
        c.dy - r * 0.82,
      )
      ..lineTo(c.dx + r * 0.84, c.dy + r * 0.12)
      ..cubicTo(
        c.dx + r * 0.3,
        c.dy + r * 0.2 - wave,
        c.dx - r * 0.2,
        c.dy + r * 0.04 + wave,
        c.dx - r * 0.6,
        c.dy + r * 0.12,
      )
      ..close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          flag,
          Offset(c.dx - r * 0.6, c.dy - r * 0.9),
          Size(r * 1.44, r * 1.1),
        ),
      ),
    );
    final k = r * 1.35;
    final em = Offset(c.dx - r * 0.14, c.dy - r * 0.36);
    final sickle = Path()
      ..moveTo(em.dx - k * 0.2, em.dy + k * 0.16)
      ..cubicTo(
        em.dx - k * 0.28,
        em.dy - k * 0.16,
        em.dx + k * 0.02,
        em.dy - k * 0.28,
        em.dx + k * 0.22,
        em.dy - k * 0.14,
      )
      ..cubicTo(
        em.dx + k * 0.02,
        em.dy - k * 0.18,
        em.dx - k * 0.12,
        em.dy - k * 0.06,
        em.dx - k * 0.1,
        em.dy + k * 0.16,
      )
      ..close();
    canvas.drawPath(sickle, fill(gold));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(em.dx + k * 0.02, em.dy - k * 0.04) & Size(k * 0.22, k * 0.1),
        Radius.circular(k * 0.02),
      ),
      fill(gold),
    );
    canvas.drawLine(
      Offset(em.dx + k * 0.13, em.dy + k * 0.06),
      Offset(em.dx + k * 0.2, em.dy + k * 0.24),
      stroke(gold, k * 0.045, cap: StrokeCap.round),
    );
  }

  void drawArmyDay(Offset c, double r, _Palette p, _Motion m) {
    drawStar(
      c + Offset(0.0, -r * 0.12),
      r * 0.56 * (1.0 + 0.04 * m.breath),
      p.accent,
    );
    final wheat = p.accent2;
    for (final side in const [-1.0, 1.0]) {
      for (var i = 0; i < 5; i++) {
        final t = i / 4.0;
        final deg = 90.0 - side * (20.0 + t * 110.0);
        final rad = deg * pi / 180.0;
        final pos = Offset(
          c.dx + cos(rad) * r * 0.86,
          c.dy + sin(rad) * r * 0.86,
        );
        final angle = (side > 0.0 ? deg : deg + 180.0);
        drawLeaf(
          pos,
          r * 0.26,
          (i % 2 == 0 ? wheat : wheat.mixWith(_white, 0.16)),
          angle,
          widthRatio: 0.5,
          vein: null,
          sideVeins: 0,
        );
      }
    }
  }

  void drawFireSafety(Offset c, double r, _Palette p, _Motion m) {
    final body = p.accent;
    final metal = p.accent2;
    final tank = Offset(c.dx - r * 0.4, c.dy - r * 0.34);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        tank & Size(r * 0.8, r * 1.24),
        Radius.circular(r * 0.17),
      ),
      gradient(matteBrush(body, tank, Size(r * 0.8, r * 1.24))),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.15, c.dy - r * 0.56) & Size(r * 0.3, r * 0.24),
        Radius.circular(r * 0.05),
      ),
      fill(metal.mixWith(_black, 0.2)),
    );
    canvas.drawLine(
      Offset(c.dx - r * 0.32, c.dy - r * 0.64),
      Offset(c.dx + r * 0.26, c.dy - r * 0.74),
      stroke(metal, r * 0.07, cap: StrokeCap.round),
    );
    final hose = Path()
      ..moveTo(c.dx + r * 0.15, c.dy - r * 0.5)
      ..cubicTo(
        c.dx + r * 0.55,
        c.dy - r * 0.5,
        c.dx + r * 0.62,
        c.dy - r * 0.2,
        c.dx + r * 0.62,
        c.dy + r * 0.02,
      );
    canvas.drawPath(hose, stroke(metal, r * 0.06, cap: StrokeCap.round));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx + r * 0.55, c.dy - r * 0.02) & Size(r * 0.14, r * 0.2),
        Radius.circular(r * 0.04),
      ),
      fill(metal.mixWith(_black, 0.1)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.26, c.dy + r * 0.06) & Size(r * 0.52, r * 0.32),
        Radius.circular(r * 0.05),
      ),
      fill(metal),
    );
    final stripe = body.mixWith(_black, 0.3).withValues(alpha: 0.3);
    canvas.drawLine(
      Offset(c.dx - r * 0.26, c.dy + r * 0.22),
      Offset(c.dx + r * 0.26, c.dy + r * 0.22),
      stroke(stripe, r * 0.03, cap: StrokeCap.round),
    );
    final local = m.progress;
    final alpha = loopEnvelope(local);
    if (alpha > 0.01) {
      canvas.drawCircle(
        Offset(c.dx + r * (0.62 + 0.1 * local), c.dy + r * (0.3 + 0.2 * local)),
        r * (0.08 + 0.1 * local),
        fill(metal.withValues(alpha: 0.45 * alpha)),
      );
    }
  }

  void drawMartyrs(Offset c, double r, _Palette p, _Motion m) {
    final stone = p.accent;
    final obelisk = Path()
      ..moveTo(c.dx - r * 0.19, c.dy + r * 0.6)
      ..lineTo(c.dx - r * 0.13, c.dy - r * 0.72)
      ..lineTo(c.dx, c.dy - r * 0.9)
      ..lineTo(c.dx + r * 0.13, c.dy - r * 0.72)
      ..lineTo(c.dx + r * 0.19, c.dy + r * 0.6)
      ..close();
    canvas.drawPath(
      obelisk,
      gradient(
        matteBrush(
          stone,
          Offset(c.dx - r * 0.19, c.dy - r * 0.9),
          Size(r * 0.38, r * 1.5),
        ),
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.46, c.dy + r * 0.54) & Size(r * 0.92, r * 0.17),
        Radius.circular(r * 0.04),
      ),
      fill(stone.mixWith(_black, 0.14)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.66, c.dy + r * 0.68) & Size(r * 1.32, r * 0.17),
        Radius.circular(r * 0.04),
      ),
      fill(stone.mixWith(_black, 0.24)),
    );
    final line = stone.mixWith(_black, 0.3).withValues(alpha: 0.3);
    for (var i = 0; i < 3; i++) {
      final y = c.dy - r * 0.42 + i * r * 0.22;
      canvas.drawLine(
        Offset(c.dx - r * 0.06, y),
        Offset(c.dx + r * 0.06, y),
        stroke(line, r * 0.03, cap: StrokeCap.round),
      );
    }
    final sway = m.sway * 3.0;
    for (final dx in const [-0.54, 0.54]) {
      final at = Offset(c.dx + dx * r, c.dy + r * 0.56);
      {
        turn(sway, at);

        drawMatteCircle(at, r * 0.16, p.accent2, shade: 0.08);
        canvas.drawCircle(
          at,
          r * 0.05,
          fill(p.accent2.mixWith(_black, 0.22).withValues(alpha: 0.5)),
        );
        canvas.restore();
      }
    }
  }

  void drawMemorialCandle(Offset c, double r, _Palette p, _Motion m) {
    final wax = p.accent;
    final flame = p.accent2;
    final body = Offset(c.dx - r * 0.2, c.dy - r * 0.16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        body & Size(r * 0.4, r * 1.06),
        Radius.circular(r * 0.08),
      ),
      gradient(matteBrush(wax, body, Size(r * 0.4, r * 1.06))),
    );
    canvas.drawLine(
      Offset(c.dx, c.dy - r * 0.16),
      Offset(c.dx, c.dy - r * 0.3),
      stroke(wax.mixWith(_black, 0.5), r * 0.035, cap: StrokeCap.round),
    );
    final flicker = 1.0 + 0.07 * m.sway2;
    canvas.drawCircle(
      Offset(c.dx, c.dy - r * 0.48),
      r * 0.8,
      gradient(
        ui.Gradient.radial(Offset(c.dx, c.dy - r * 0.48), r * 0.8, [
          flame.withValues(alpha: 0.22),
          flame.withValues(alpha: 0),
        ]),
      ),
    );
    drawFlame(Offset(c.dx, c.dy - r * 0.3), r * 0.36 * flicker, flame);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.36, c.dy + r * 0.86) & Size(r * 0.72, r * 0.13),
        Radius.circular(r * 0.05),
      ),
      fill(wax.mixWith(_black, 0.16)),
    );
  }

  void drawBookStack(Offset c, double r, _Palette p, _Motion m) {
    final books = const [
      (-0.78, 0.38, 1.56),
      (-0.66, 0.08, 1.32),
      (-0.54, -0.22, 1.08),
    ];
    for (final (i, (x, y, w)) in books.indexed) {
      final tone = (i % 2 == 0 ? p.accent : p.accent.mixWith(_white, 0.22));
      final topLeft = Offset(c.dx + x * r, c.dy + y * r);
      final size = Size(w * r, r * 0.26);
      canvas.drawRRect(
        RRect.fromRectAndRadius(topLeft & size, Radius.circular(r * 0.05)),
        gradient(matteBrush(tone, topLeft, size)),
      );
      canvas.drawLine(
        Offset(topLeft.dx + r * 0.08, topLeft.dy + r * 0.06),
        Offset(topLeft.dx + r * 0.08, topLeft.dy + r * 0.2),
        stroke(
          tone.mixWith(_black, 0.3).withValues(alpha: 0.3),
          r * 0.03,
          cap: StrokeCap.round,
        ),
      );
    }
    final ribbon = p.accent2;
    final sway = m.sway * 4.0;
    {
      turn(sway, Offset(c.dx + r * 0.28, c.dy - r * 0.2));

      canvas.drawLine(
        Offset(c.dx + r * 0.28, c.dy - r * 0.2),
        Offset(c.dx + r * 0.28, c.dy + r * 0.22),
        stroke(ribbon, r * 0.07, cap: StrokeCap.round),
      );
      final tail = Path()
        ..moveTo(c.dx + r * 0.22, c.dy + r * 0.2)
        ..lineTo(c.dx + r * 0.34, c.dy + r * 0.2)
        ..lineTo(c.dx + r * 0.28, c.dy + r * 0.34)
        ..close();
      canvas.drawPath(tail, fill(ribbon));
      canvas.restore();
    }
  }

  void drawMuseum(Offset c, double r, _Palette p, _Motion m) {
    final stone = p.accent;
    final column = p.accent2;
    final pediment = Path()
      ..moveTo(c.dx - r * 0.86, c.dy - r * 0.34)
      ..lineTo(c.dx, c.dy - r * 0.9)
      ..lineTo(c.dx + r * 0.86, c.dy - r * 0.34)
      ..close();
    canvas.drawPath(
      pediment,
      gradient(
        matteBrush(
          stone,
          Offset(c.dx - r * 0.86, c.dy - r * 0.9),
          Size(r * 1.72, r * 0.56),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      final x = c.dx - r * 0.66 + i * r * 0.44;
      final topLeft = Offset(x - r * 0.085, c.dy - r * 0.28);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          topLeft & Size(r * 0.17, r * 0.82),
          Radius.circular(r * 0.03),
        ),
        gradient(matteBrush(column, topLeft, Size(r * 0.17, r * 0.82))),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.9, c.dy + r * 0.5) & Size(r * 1.8, r * 0.17),
        Radius.circular(r * 0.04),
      ),
      fill(stone.mixWith(_black, 0.16)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.98, c.dy + r * 0.7) & Size(r * 1.96, r * 0.15),
        Radius.circular(r * 0.04),
      ),
      fill(stone.mixWith(_black, 0.28)),
    );
    canvas.drawCircle(
      Offset(c.dx, c.dy - r * 0.58),
      r * 0.07,
      fill(column.withValues(alpha: 0.35 + 0.3 * m.breath)),
    );
  }

  void drawWaterLantern(Offset c, double r, _Palette p, _Motion m) {
    final bob = m.sway * r * 0.05;
    final base = Offset(c.dx, c.dy + r * 0.36 + bob);
    final petal = p.accent;
    drawLeaf(
      base,
      r * 0.62,
      petal.mixWith(_black, 0.08),
      -42.0,
      widthRatio: 0.52,
      vein: null,
      sideVeins: 0,
    );
    drawLeaf(
      base,
      r * 0.62,
      petal.mixWith(_black, 0.08),
      42.0,
      widthRatio: 0.52,
      vein: null,
      sideVeins: 0,
    );
    drawLeaf(
      base,
      r * 0.74,
      petal.mixWith(_white, 0.16),
      0.0,
      widthRatio: 0.5,
      vein: petal.mixWith(_black, 0.25).withValues(alpha: 0.35),
      sideVeins: 1,
    );
    drawFlame(
      Offset(c.dx, c.dy + r * 0.12 + bob),
      r * 0.24,
      petal.mixWith(_white, 0.45),
    );
    final water = p.accent2;
    drawWave(
      Offset(c.dx, c.dy + r * 0.62),
      r * 0.85,
      r * 0.07,
      water.withValues(alpha: 0.75),
      r * 0.05,
    );
    drawWave(
      Offset(c.dx, c.dy + r * 0.82),
      r * 0.6,
      r * 0.06,
      water.withValues(alpha: 0.5),
      r * 0.045,
    );
  }

  void drawRobe(Offset c, double r, _Palette p, _Motion m) {
    drawMatteCircle(c + Offset(r * 0.66, -r * 0.74), r * 0.2, p.accent2);
    final cloth = p.accent;
    final robe = Path()
      ..moveTo(c.dx - r * 0.26, c.dy - r * 0.62)
      ..lineTo(c.dx + r * 0.26, c.dy - r * 0.62)
      ..lineTo(c.dx + r * 0.78, c.dy - r * 0.2)
      ..lineTo(c.dx + r * 0.6, c.dy + r * 0.06)
      ..lineTo(c.dx + r * 0.4, c.dy - r * 0.1)
      ..lineTo(c.dx + r * 0.46, c.dy + r * 0.86)
      ..lineTo(c.dx - r * 0.46, c.dy + r * 0.86)
      ..lineTo(c.dx - r * 0.4, c.dy - r * 0.1)
      ..lineTo(c.dx - r * 0.6, c.dy + r * 0.06)
      ..lineTo(c.dx - r * 0.78, c.dy - r * 0.2)
      ..close();
    canvas.drawPath(
      robe,
      gradient(
        matteBrush(
          cloth,
          Offset(c.dx - r * 0.78, c.dy - r * 0.62),
          Size(r * 1.56, r * 1.48),
        ),
      ),
    );
    final seam = cloth.mixWith(_black, 0.28).withValues(alpha: 0.42);
    canvas.drawLine(
      Offset(c.dx - r * 0.2, c.dy - r * 0.62),
      Offset(c.dx + r * 0.12, c.dy + r * 0.1),
      stroke(seam, r * 0.04, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.2, c.dy - r * 0.62),
      Offset(c.dx - r * 0.04, c.dy + r * 0.02),
      stroke(seam, r * 0.04, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx - r * 0.42, c.dy + r * 0.28),
      Offset(c.dx + r * 0.42, c.dy + r * 0.28),
      stroke(seam, r * 0.05, cap: StrokeCap.round),
    );
    final hem = m.sway * r * 0.04;
    canvas.drawLine(
      Offset(c.dx - r * 0.46, c.dy + r * 0.86),
      Offset(c.dx + r * 0.46, c.dy + r * 0.86 + hem),
      stroke(seam, r * 0.035, cap: StrokeCap.round),
    );
  }

  void drawSkyLantern(Offset c, double r, _Palette p, _Motion m) {
    final lift = m.sway * r * 0.06;
    final o = c + Offset(0.0, lift);
    final paper = p.accent;
    final body = Path()
      ..moveTo(o.dx - r * 0.46, o.dy - r * 0.7)
      ..cubicTo(
        o.dx - r * 0.3,
        o.dy - r * 0.94,
        o.dx + r * 0.3,
        o.dy - r * 0.94,
        o.dx + r * 0.46,
        o.dy - r * 0.7,
      )
      ..lineTo(o.dx + r * 0.28, o.dy + r * 0.34)
      ..lineTo(o.dx - r * 0.28, o.dy + r * 0.34)
      ..close();
    canvas.drawPath(
      body,
      gradient(
        matteBrush(
          paper,
          Offset(o.dx - r * 0.46, o.dy - r * 0.76),
          Size(r * 0.92, r * 1.1),
        ),
      ),
    );
    canvas.drawPath(
      body,
      stroke(
        paper.mixWith(_black, 0.25).withValues(alpha: 0.32),
        r * 0.035,
        join: StrokeJoin.round,
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(o.dx - r * 0.33, o.dy + r * 0.28) & Size(r * 0.66, r * 0.11),
        Radius.circular(r * 0.04),
      ),
      fill(paper.mixWith(_black, 0.22)),
    );
    drawFlame(
      Offset(o.dx, o.dy + r * 0.3),
      r * 0.24 * (1.0 + 0.08 * m.sway2),
      p.accent2,
    );
    final rib = paper.mixWith(_black, 0.22).withValues(alpha: 0.28);
    canvas.drawLine(
      Offset(o.dx, o.dy - r * 0.76),
      Offset(o.dx, o.dy + r * 0.3),
      stroke(rib, r * 0.03, cap: StrokeCap.round),
    );
  }

  void drawWillow(Offset c, double r, _Palette p, _Motion m) {
    final willow = p.accent;
    final anchor = Offset(c.dx - r * 0.72, c.dy - r * 0.88);
    {
      turn(m.sway * 3.5, anchor);

      final branch = Path()
        ..moveTo(anchor.dx, anchor.dy)
        ..cubicTo(
          c.dx - r * 0.2,
          c.dy - r * 0.78,
          c.dx + r * 0.26,
          c.dy - r * 0.36,
          c.dx + r * 0.16,
          c.dy + r * 0.4,
        );
      canvas.drawPath(
        branch,
        stroke(willow.mixWith(_black, 0.25), r * 0.05, cap: StrokeCap.round),
      );
      final leaves = const [
        (-0.34, -0.66, -20.0),
        (-0.06, -0.52, 14.0),
        (0.14, -0.28, 28.0),
        (0.22, 0.02, 38.0),
        (0.18, 0.3, 48.0),
      ];
      for (final (i, (dx, dy, angle)) in leaves.indexed) {
        final tone = (i % 2 == 0 ? willow : willow.mixWith(_white, 0.18));
        drawLeaf(
          Offset(c.dx + dx * r, c.dy + dy * r),
          r * 0.36,
          tone,
          angle,
          widthRatio: 0.32,
          vein: tone.mixWith(_black, 0.25).withValues(alpha: 0.35),
          sideVeins: 0,
        );
      }
      canvas.restore();
    }
    drawWave(
      Offset(c.dx + r * 0.1, c.dy + r * 0.68),
      r * 0.7,
      r * 0.07,
      p.accent2.withValues(alpha: 0.7),
      r * 0.05,
    );
    drawWave(
      Offset(c.dx - r * 0.1, c.dy + r * 0.86),
      r * 0.55,
      r * 0.06,
      p.accent2.withValues(alpha: 0.45),
      r * 0.045,
    );
  }

  void drawQingtuan(Offset c, double r, _Palette p, _Motion m) {
    drawMatteOval(
      Offset(c.dx - r * 0.88, c.dy + r * 0.3),
      Size(r * 1.76, r * 0.42),
      p.accent2,
      shade: 0.14,
    );
    final balls = const [(-0.4, 0.14), (0.4, 0.14), (0.0, -0.14)];
    for (final (i, (dx, dy)) in balls.indexed) {
      final tone = (i == 2 ? p.accent : p.accent.mixWith(_black, 0.08));
      drawMatteCircle(
        Offset(c.dx + dx * r, c.dy + dy * r),
        r * 0.31,
        tone,
        shade: 0.14,
      );
    }
    final leaf = p.accent.mixWith(_black, 0.18);
    drawLeaf(
      c + Offset(r * 0.52, r * 0.42),
      r * 0.5,
      leaf,
      58.0 + m.sway * 3.0,
      widthRatio: 0.4,
      vein: leaf.mixWith(_black, 0.3).withValues(alpha: 0.4),
      sideVeins: 1,
    );
    final sesame = p.accent2.mixWith(_black, 0.35).withValues(alpha: 0.4);
    canvas.drawCircle(
      Offset(c.dx - r * 0.08, c.dy - r * 0.2),
      r * 0.022,
      fill(sesame),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.06, c.dy - r * 0.12),
      r * 0.022,
      fill(sesame),
    );
  }

  void drawPumpkin(Offset c, double r, _Palette p, _Motion m) {
    final pumpkin = p.accent;
    drawMatteOval(
      Offset(c.dx - r * 0.84, c.dy - r * 0.48),
      Size(r * 1.68, r * 1.14),
      pumpkin.mixWith(_black, 0.08),
    );
    drawMatteOval(
      Offset(c.dx - r * 0.58, c.dy - r * 0.56),
      Size(r * 1.16, r * 1.26),
      pumpkin,
    );
    drawMatteOval(
      Offset(c.dx - r * 0.28, c.dy - r * 0.6),
      Size(r * 0.56, r * 1.32),
      pumpkin.mixWith(_white, 0.1),
    );
    final rib = pumpkin.mixWith(_black, 0.24).withValues(alpha: 0.3);
    canvas.drawLine(
      Offset(c.dx - r * 0.29, c.dy - r * 0.54),
      Offset(c.dx - r * 0.3, c.dy + r * 0.66),
      stroke(rib, r * 0.03, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.29, c.dy - r * 0.54),
      Offset(c.dx + r * 0.3, c.dy + r * 0.66),
      stroke(rib, r * 0.03, cap: StrokeCap.round),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.09, c.dy - r * 0.82) & Size(r * 0.18, r * 0.3),
        Radius.circular(r * 0.05),
      ),
      fill(p.accent2.mixWith(_black, 0.35)),
    );
    final leaf = p.accent2;
    drawLeaf(
      c + Offset(r * 0.08, c.dy - r * 0.7),
      r * 0.46,
      leaf,
      58.0 + m.sway * 3.0,
      widthRatio: 0.5,
      vein: leaf.mixWith(_black, 0.3).withValues(alpha: 0.4),
      sideVeins: 1,
    );
  }

  void drawStar(
    Offset c,
    double r,
    Color color, {
    int points = 5,
    double inner = 0.46,
  }) {
    final step = pi * 2.0 / (points * 2);
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final rad = -pi / 2.0 + i * step;
      final reach = (i % 2 == 0 ? r : r * inner);
      final x = c.dx + cos(rad) * reach;
      final y = c.dy + sin(rad) * reach;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          color,
          Offset(c.dx - r, c.dy - r),
          Size(r * 2.0, r * 2.0),
          shade: 0.1,
          lift: 0.08,
        ),
      ),
    );
  }

  void drawHeart(Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy + r * 0.9)
      ..cubicTo(
        c.dx - r * 1.2,
        c.dy + r * 0.15,
        c.dx - r * 0.8,
        c.dy - r * 0.95,
        c.dx,
        c.dy - r * 0.32,
      )
      ..cubicTo(
        c.dx + r * 0.8,
        c.dy - r * 0.95,
        c.dx + r * 1.2,
        c.dy + r * 0.15,
        c.dx,
        c.dy + r * 0.9,
      )
      ..close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          color,
          Offset(c.dx - r, c.dy - r),
          Size(r * 2.0, r * 2.0),
          shade: 0.1,
          lift: 0.07,
        ),
      ),
    );
  }

  void drawFlame(Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..cubicTo(
        c.dx + r * 0.62,
        c.dy - r * 0.4,
        c.dx + r * 0.55,
        c.dy + r * 0.1,
        c.dx,
        c.dy + r * 0.1,
      )
      ..cubicTo(
        c.dx - r * 0.55,
        c.dy + r * 0.1,
        c.dx - r * 0.62,
        c.dy - r * 0.4,
        c.dx,
        c.dy - r,
      )
      ..close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          color,
          Offset(c.dx - r * 0.6, c.dy - r),
          Size(r * 1.2, r * 1.1),
          shade: 0.08,
          lift: 0.08,
        ),
      ),
    );
    final inner = Path()
      ..moveTo(c.dx, c.dy - r * 0.55)
      ..cubicTo(
        c.dx + r * 0.32,
        c.dy - r * 0.2,
        c.dx + r * 0.28,
        c.dy + r * 0.02,
        c.dx,
        c.dy + r * 0.02,
      )
      ..cubicTo(
        c.dx - r * 0.28,
        c.dy + r * 0.02,
        c.dx - r * 0.32,
        c.dy - r * 0.2,
        c.dx,
        c.dy - r * 0.55,
      )
      ..close();
    canvas.drawPath(
      inner,
      fill(color.mixWith(_white, 0.28).withValues(alpha: 0.5)),
    );
  }

  void drawWave(Offset c, double halfW, double amp, Color color, double width) {
    final path = Path()
      ..moveTo(c.dx - halfW, c.dy)
      ..cubicTo(
        c.dx - halfW * 0.5,
        c.dy - amp,
        c.dx - halfW * 0.5,
        c.dy + amp,
        c.dx,
        c.dy,
      )
      ..cubicTo(
        c.dx + halfW * 0.5,
        c.dy - amp,
        c.dx + halfW * 0.5,
        c.dy + amp,
        c.dx + halfW,
        c.dy,
      );
    canvas.drawPath(path, stroke(color, width, cap: StrokeCap.round));
  }
}
