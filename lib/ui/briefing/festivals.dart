part of 'art.dart';

extension _Festivals on _Illustration {
  void drawFestiveMotif(
    DayMotif decor,
    Offset c,
    double r,
    _Palette p,
    _Motion m,
    bool isDark,
    int dayIndex,
    int totalDays,
  ) {
    switch (decor) {
      case DayMotif.newYear:
        drawBurst(
          c + Offset(-r * 0.1, -r * 0.15),
          r * 0.95,
          p.accent2,
          12,
          progress: (m.progress2 + 0.3) % 1.0,
        );
        drawBurst(
          c + Offset(r * 0.5, r * 0.62),
          r * 0.45,
          p.accent,
          8,
          progress: (m.progress2 + 0.8) % 1.0,
        );

      case DayMotif.newYearsEve:
        drawBurst(
          c + Offset(-r * 0.15, -r * 0.2),
          r * 0.9,
          p.accent,
          12,
          progress: (m.progress2 + 0.3) % 1.0,
        );
        drawBurst(
          c + Offset(r * 0.5, r * 0.62),
          r * 0.48,
          p.accent2,
          8,
          progress: (m.progress2 + 0.8) % 1.0,
        );

      case DayMotif.nationalDay:
        drawBurst(
          c + Offset(-r * 0.1, -r * 0.1),
          r,
          p.accent2,
          14,
          progress: (m.progress2 + 0.3) % 1.0,
        );
        drawBurst(
          c + Offset(r * 0.5, r * 0.62),
          r * 0.46,
          p.accent,
          8,
          progress: (m.progress2 + 0.8) % 1.0,
        );

      case DayMotif.lunarEve:
        drawLantern(c, r, p.accent, p.accent2, sway: m.sway);
      case DayMotif.springFestival:
        drawLantern(
          c + Offset(-r * 0.15, r * 0.1),
          r * 0.82,
          p.accent,
          p.accent2,
          sway: m.sway,
        );
        drawBurst(
          c + Offset(r * 0.6, -r * 0.75),
          r * 0.42,
          p.accent2,
          8,
          progress: m.progress2,
        );

      case DayMotif.lantern:
        drawLantern(
          c + Offset(-r * 0.25, -r * 0.05),
          r * 0.72,
          p.accent,
          p.accent2,
          sway: m.sway,
        );
        drawLantern(
          c + Offset(r * 0.55, r * 0.35),
          r * 0.5,
          p.accent,
          p.accent2,
          sway: m.sway2 * 0.8,
        );

      case DayMotif.dragonBoat:
        drawZongzi(
          c + Offset(0.0, m.sway * r * 0.04),
          r,
          p.accent,
          p.accent2,
          const Color(0xFFE9D8A6),
        );
      case DayMotif.midAutumn:
        drawMoon(
          c,
          r,
          p.accent,
          (isDark ? p.overlay : p.overlay.mixWith(_white, 0.62)),
          drift: m.sway,
          glow: m.breath,
        );
      case DayMotif.doubleNinth:
        drawChrysanthemum(c, r, p.accent, p.accent2, spin: m.spin);
      case DayMotif.laba:
        drawBowl(c, r, p.accent, p.accent2, phase: m.progress);
      case DayMotif.qingming:
        drawRain(c, r, p.overlay, m.progress2);
        drawSprout(
          c + Offset(r * 0.05, r * 0.1),
          r * 0.85,
          p.accent,
          p.accent.mixWith(_black, 0.2),
          sway: m.sway,
        );

      case DayMotif.holiday:
        drawHolidayDots(
          c,
          r,
          p.accent,
          p.accent2,
          dayIndex,
          totalDays,
          breath: m.breath,
        );
      default:
        return;
    }
  }

  Shader matteBrush(
    Color color,
    Offset topLeft,
    Size size, {
    double shade = 0.12,
    double lift = 0.06,
  }) => ui.Gradient.linear(
    topLeft,
    Offset(topLeft.dx + size.width, topLeft.dy + size.height),
    [color.mixWith(_white, lift), color, color.mixWith(_black, shade)],
    const [0, .5, 1],
  );

  void drawMatteOval(
    Offset topLeft,
    Size size,
    Color color, {
    double shade = 0.12,
    double lift = 0.06,
  }) {
    canvas.drawOval(
      topLeft & size,
      gradient(matteBrush(color, topLeft, size, shade: shade, lift: lift)),
    );
  }

  void drawMatteCircle(
    Offset center,
    double radius,
    Color color, {
    double shade = 0.12,
    double lift = 0.06,
  }) {
    canvas.drawCircle(
      center,
      radius,
      gradient(
        matteBrush(
          color,
          Offset(center.dx - radius, center.dy - radius),
          Size(radius * 2.0, radius * 2.0),
          shade: shade,
          lift: lift,
        ),
      ),
    );
  }

  void drawLeaf(
    Offset c,
    double length,
    Color color,
    double angle, {
    double widthRatio = 0.4,
    Color? vein,
    int sideVeins = 2,
  }) {
    final half = length * widthRatio / 2.0;
    {
      turn(angle, c);

      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..cubicTo(
          c.dx + half * 1.3,
          c.dy - length * 0.22,
          c.dx + half * 1.05,
          c.dy - length * 0.78,
          c.dx,
          c.dy - length,
        )
        ..cubicTo(
          c.dx - half * 1.05,
          c.dy - length * 0.78,
          c.dx - half * 1.3,
          c.dy - length * 0.22,
          c.dx,
          c.dy,
        )
        ..close();
      canvas.drawPath(
        path,
        gradient(
          matteBrush(
            color,
            Offset(c.dx - half, c.dy - length),
            Size(half * 2.0, length),
            shade: 0.1,
            lift: 0.05,
          ),
        ),
      );
      if (vein case final v?) {
        canvas.drawLine(
          Offset(c.dx, c.dy),
          Offset(c.dx, c.dy - length * 0.9),
          stroke(v, length * 0.035, cap: StrokeCap.round),
        );
        for (var i = 1; i <= sideVeins; i++) {
          final t = i / (sideVeins + 1.0);
          final y = c.dy - length * t;
          final reach = half * (0.82 - 0.32 * t);
          final side = v.withValues(alpha: v.a * 0.7);
          canvas.drawLine(
            Offset(c.dx, y),
            Offset(c.dx - reach, y - length * 0.11),
            stroke(side, length * 0.025, cap: StrokeCap.round),
          );
          canvas.drawLine(
            Offset(c.dx, y),
            Offset(c.dx + reach, y - length * 0.11),
            stroke(side, length * 0.025, cap: StrokeCap.round),
          );
        }
      }
      canvas.restore();
    }
  }

  void drawSparkle(Offset c, double r, Color color) {
    final k = r * 0.14;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, fill(color));
  }

  void drawCloud(Offset c, double r, Color color, {double alpha = 1.0}) {
    final col = color.withValues(alpha: color.a * alpha);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r, c.dy - r * 0.06) & Size(r * 2.0, r * 0.34),
        Radius.circular(r * 0.17),
      ),
      fill(col),
    );
    canvas.drawCircle(
      Offset(c.dx - r * 0.45, c.dy - r * 0.1),
      r * 0.3,
      fill(col),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.1, c.dy - r * 0.22),
      r * 0.4,
      fill(col),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.58, c.dy - r * 0.06),
      r * 0.24,
      fill(col),
    );
  }

  void drawBurst(
    Offset c,
    double r,
    Color color,
    int rays, {
    double progress = 0.0,
  }) {
    final alpha = loopEnvelope(progress, fadeIn: 0.08, fadeOut: 0.16);
    if (alpha <= 0.01) {
      return;
    }
    final dissipate = 1.0 - ((progress - 0.6) / 0.4).clamp(0.0, 1.0);
    final reach = r * (0.55 + 0.45 * easeOut(progress));
    final rayWidth = r * 0.075 * (0.4 + 0.6 * dissipate);
    final dot = r * 0.065 * dissipate;
    canvas.drawCircle(
      c,
      reach,
      gradient(
        ui.Gradient.radial(c, reach, [
          color.withValues(alpha: 0.26 * alpha * dissipate),
          color.withValues(alpha: 0.0),
        ]),
      ),
    );
    for (var i = 0; i < rays; i++) {
      final angle = (i.toDouble() / rays) * 2.0 * pi;
      final dir = Offset(cos(angle), sin(angle));
      final outer = (i % 2 == 0 ? reach : reach * 0.66);
      canvas.drawLine(
        c + dir * (outer * 0.34),
        c + dir * outer,
        stroke(color.withValues(alpha: alpha), rayWidth, cap: StrokeCap.round),
      );
      if (dot > 0.001) {
        canvas.drawCircle(
          c + dir * (outer + r * 0.12),
          dot,
          fill(color.withValues(alpha: alpha)),
        );
      }
    }
    final innerRays = rays ~/ 2;
    for (var i = 0; i < innerRays; i++) {
      final angle = ((i + 0.5) / innerRays) * 2.0 * pi;
      final dir = Offset(cos(angle), sin(angle));
      canvas.drawLine(
        c + dir * (reach * 0.12),
        c + dir * (reach * 0.28),
        stroke(
          color.withValues(alpha: alpha * 0.7),
          rayWidth * 0.85,
          cap: StrokeCap.round,
        ),
      );
    }
    if (dissipate > 0.02) {
      canvas.drawCircle(
        c,
        r * 0.1 * dissipate,
        fill(color.withValues(alpha: alpha * 0.55)),
      );
    }
  }

  void drawLantern(
    Offset c,
    double r,
    Color body,
    Color gold, {
    double sway = 0.0,
  }) {
    {
      turn(sway * 3.5, Offset(c.dx, c.dy - r * 1.35));

      canvas.drawLine(
        Offset(c.dx, c.dy - r * 1.35),
        Offset(c.dx, c.dy - r * 0.96),
        stroke(gold.withValues(alpha: 0.6), r * 0.045, cap: StrokeCap.round),
      );
      final w = r * 1.5;
      final h = r * 1.7;
      final topLeft = Offset(c.dx - w / 2.0, c.dy - h / 2.0);
      final size = Size(w, h);
      canvas.drawOval(
        topLeft & size,
        gradient(matteBrush(body, topLeft, size, shade: 0.14, lift: 0.05)),
      );
      for (final k in const [0.36, 0.68]) {
        canvas.drawOval(
          Offset(c.dx - w * k / 2.0, topLeft.dy) & Size(w * k, h),
          stroke(gold.withValues(alpha: 0.42), r * 0.032),
        );
      }
      canvas.drawOval(
        topLeft & size,
        stroke(body.mixWith(_black, 0.22).withValues(alpha: 0.35), r * 0.028),
      );
      final capShade = gold.mixWith(_black, 0.18);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset(c.dx - r * 0.3, c.dy - r * 0.99) & Size(r * 0.6, r * 0.15),
          Radius.circular(r * 0.06),
        ),
        fill(gold),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset(c.dx - r * 0.34, c.dy - r * 0.86) & Size(r * 0.68, r * 0.05),
          Radius.circular(r * 0.025),
        ),
        fill(capShade),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset(c.dx - r * 0.3, c.dy + r * 0.84) & Size(r * 0.6, r * 0.15),
          Radius.circular(r * 0.06),
        ),
        fill(gold),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset(c.dx - r * 0.34, c.dy + r * 0.81) & Size(r * 0.68, r * 0.05),
          Radius.circular(r * 0.025),
        ),
        fill(capShade),
      );
      canvas.drawCircle(Offset(c.dx, c.dy + r * 1.05), r * 0.065, fill(gold));
      for (var i = -1; i <= 1; i++) {
        canvas.drawLine(
          Offset(c.dx + i * r * 0.05, c.dy + r * 1.1),
          Offset(c.dx + i * r * 0.13, c.dy + r * 1.36),
          stroke(gold.withValues(alpha: 0.8), r * 0.035, cap: StrokeCap.round),
        );
      }
      canvas.restore();
    }
  }

  void drawMoon(
    Offset c,
    double r,
    Color moon,
    Color cloud, {
    double drift = 0.0,
    double glow = 0.5,
  }) {
    canvas.drawCircle(
      c,
      r * 1.4,
      gradient(
        ui.Gradient.radial(c, r * 1.4, [
          moon.mixWith(_white, 0.35),
          moon.withValues(alpha: 0.0),
        ]),
        0.16 + 0.2 * glow,
      ),
    );
    final discR = r * 0.78;
    drawMatteCircle(c, discR, moon, shade: 0.1, lift: 0.07);
    final mare = moon.mixWith(_black, 0.1).withValues(alpha: 0.28);
    canvas.drawCircle(
      c + Offset(-discR * 0.28, -discR * 0.18),
      discR * 0.22,
      fill(mare),
    );
    canvas.drawCircle(
      c + Offset(discR * 0.12, discR * 0.1),
      discR * 0.15,
      fill(mare),
    );
    canvas.drawCircle(
      c + Offset(-discR * 0.05, discR * 0.36),
      discR * 0.09,
      fill(mare),
    );
    drawCloud(
      c + Offset(-r * 0.2 + drift * r * 0.07, r * 0.55),
      r * 0.6,
      cloud,
      alpha: 0.78,
    );
    drawCloud(
      c + Offset(r * 0.3 - drift * r * 0.07, r * 0.85),
      r * 0.42,
      cloud,
      alpha: 0.6,
    );
  }

  void drawZongzi(Offset c, double r, Color leaf, Color vein, Color string) {
    final apex = Offset(c.dx, c.dy - r * 0.85);
    final left = Offset(c.dx - r * 0.82, c.dy + r * 0.62);
    final right = Offset(c.dx + r * 0.82, c.dy + r * 0.62);
    final path = Path()
      ..moveTo(apex.dx, apex.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(left.dx, left.dy)
      ..close();
    canvas.drawPath(path, stroke(leaf, r * 0.2, join: StrokeJoin.round));
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          leaf,
          Offset(c.dx - r, c.dy - r),
          Size(r * 2.0, r * 2.0),
          shade: 0.12,
          lift: 0.06,
        ),
      ),
    );
    final wrap = leaf.mixWith(_black, 0.25).withValues(alpha: 0.5);
    for (var i = 1; i <= 3; i++) {
      final t = i / 4.0;
      final y = apex.dy + (left.dy - apex.dy) * t;
      final half = r * 0.82 * t * 0.8;
      canvas.drawLine(
        Offset(c.dx - half, y + r * 0.05),
        Offset(c.dx + half, y - r * 0.07),
        stroke(wrap, r * 0.032, cap: StrokeCap.round),
      );
    }
    for (var i = 1; i <= 2; i++) {
      final t = (i + 0.5) / 4.0;
      final y = apex.dy + (left.dy - apex.dy) * t;
      final half = r * 0.82 * t * 0.8;
      canvas.drawLine(
        Offset(c.dx - half, y - r * 0.06),
        Offset(c.dx + half, y + r * 0.05),
        stroke(vein.withValues(alpha: 0.55), r * 0.032, cap: StrokeCap.round),
      );
    }
    canvas.drawLine(
      Offset(c.dx - r * 0.5, c.dy - r * 0.02),
      Offset(c.dx + r * 0.5, c.dy + r * 0.12),
      stroke(string, r * 0.06, cap: StrokeCap.round),
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.3, c.dy + r * 0.08),
      r * 0.075,
      fill(string),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.3, c.dy + r * 0.12),
      Offset(c.dx + r * 0.42, c.dy + r * 0.42),
      stroke(string.withValues(alpha: 0.85), r * 0.045, cap: StrokeCap.round),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.3, c.dy + r * 0.12),
      Offset(c.dx + r * 0.22, c.dy + r * 0.46),
      stroke(string.withValues(alpha: 0.85), r * 0.045, cap: StrokeCap.round),
    );
  }

  void drawChrysanthemum(
    Offset c,
    double r,
    Color petal,
    Color core, {
    double spin = 0.0,
  }) {
    {
      turn(spin, c);

      for (final (index, length) in const [1.0, 0.76, 0.52].indexed) {
        final count = 16 - index * 2;
        final color = petal.mixWith(_white, 0.09 * index);
        final len = r * length;
        final wid = r * 0.115 * (1.0 - index * 0.12);
        {
          turn(index * 11.0, c);

          for (var i = 0; i < count; i++) {
            {
              turn(i * 360.0 / count, c);

              final path = Path()
                ..moveTo(c.dx, c.dy)
                ..cubicTo(
                  c.dx + wid,
                  c.dy - len * 0.3,
                  c.dx + wid * 0.85,
                  c.dy - len * 0.8,
                  c.dx,
                  c.dy - len,
                )
                ..cubicTo(
                  c.dx - wid * 0.85,
                  c.dy - len * 0.8,
                  c.dx - wid,
                  c.dy - len * 0.3,
                  c.dx,
                  c.dy,
                )
                ..close();
              canvas.drawPath(path, fill(color));
              canvas.restore();
            }
          }
          canvas.restore();
        }
      }
      canvas.restore();
    }
    drawMatteCircle(c, r * 0.19, core, shade: 0.14);
    for (var i = 0; i < 8; i++) {
      final a = i * pi / 4.0;
      canvas.drawCircle(
        c + Offset(cos(a), sin(a)) * r * 0.12,
        r * 0.022,
        fill(core.mixWith(_black, 0.2).withValues(alpha: 0.55)),
      );
    }
  }

  void drawBowl(
    Offset c,
    double r,
    Color bowl,
    Color cream, {
    double phase = 0.0,
  }) {
    final rimY = c.dy + r * 0.05;
    final halfW = r * 0.85;
    final bowlPath = Path()
      ..moveTo(c.dx - halfW, rimY)
      ..lineTo(c.dx + halfW, rimY)
      ..arcTo(
        Rect.fromLTRB(
          c.dx - halfW,
          rimY - r * 0.9,
          c.dx + halfW,
          rimY + r * 0.9,
        ),
        (0.0) * _degree,
        (180.0) * _degree,
        false,
      )
      ..close();
    canvas.drawPath(
      bowlPath,
      gradient(
        matteBrush(
          bowl,
          Offset(c.dx - halfW, rimY),
          Size(halfW * 2.0, r * 0.9),
          shade: 0.14,
          lift: 0.05,
        ),
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.32, rimY + r * 0.82) & Size(r * 0.64, r * 0.12),
        Radius.circular(r * 0.05),
      ),
      fill(bowl.mixWith(_black, 0.18)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(c.dx - r * 0.95, rimY - r * 0.09) & Size(r * 1.9, r * 0.18),
        Radius.circular(r * 0.09),
      ),
      fill(bowl.mixWith(_white, 0.16)),
    );
    canvas.drawLine(
      Offset(c.dx - r * 0.78, rimY + r * 0.09),
      Offset(c.dx + r * 0.78, rimY + r * 0.09),
      stroke(
        bowl.mixWith(_black, 0.2).withValues(alpha: 0.45),
        r * 0.028,
        cap: StrokeCap.round,
      ),
    );
    canvas.drawOval(
      Offset(c.dx - r * 0.78, rimY - r * 0.13) & Size(r * 1.56, r * 0.16),
      fill(bowl.mixWith(cream, 0.55)),
    );
    for (var i = -1; i <= 1; i++) {
      final local = (phase + (i + 1) * 0.33) % 1.0;
      final alpha = loopEnvelope(local, fadeIn: 0.2, fadeOut: 0.4);
      if (alpha <= 0.01) {
        continue;
      }
      final x = c.dx + i * r * 0.36;
      final top = rimY - r * (0.3 + local * 0.5);
      final steam = Path()
        ..moveTo(x, top)
        ..cubicTo(
          x + r * 0.13,
          top - r * 0.16,
          x - r * 0.13,
          top - r * 0.32,
          x,
          top - r * 0.48,
        );
      canvas.drawPath(
        steam,
        stroke(
          cream.withValues(alpha: alpha * 0.8),
          r * 0.065,
          cap: StrokeCap.round,
        ),
      );
    }
  }

  void drawRain(
    Offset c,
    double r,
    Color color,
    double phase, {
    int count = 6,
  }) {
    for (final (i, (dx, dy)) in const [
      (-0.9, -0.6),
      (-0.35, -0.15),
      (0.2, -0.75),
      (0.75, -0.2),
      (-0.7, 0.35),
      (0.45, 0.45),
    ].take(count).indexed) {
      final local = (phase + i * 0.17) % 1.0;
      final alpha = loopEnvelope(local, fadeIn: 0.18, fadeOut: 0.35) * 0.85;
      if (alpha <= 0.01) {
        continue;
      }
      final start = Offset(
        c.dx + dx * r - local * r * 0.22,
        c.dy + (dy - 0.35 + local * 0.8) * r,
      );
      final len = r * (0.34 + 0.1 * (i % 3));
      canvas.drawLine(
        start,
        Offset(start.dx - len * 0.33, start.dy + len),
        stroke(color.withValues(alpha: alpha), r * 0.05, cap: StrokeCap.round),
      );
    }
  }

  void drawHolidayDots(
    Offset c,
    double r,
    Color accent,
    Color soft,
    int dayIndex,
    int totalDays, {
    double breath = 0.0,
  }) {
    final count = totalDays.clamp(1, 9);
    final gap = r * 0.14;
    final diameter = min(r * 0.32, (r * 2.2 - gap * (count - 1)) / count);
    final totalWidth = diameter * count + gap * (count - 1);
    final startX = c.dx - totalWidth / 2.0;
    final cy = c.dy;
    canvas.drawLine(
      Offset(startX + diameter / 2.0, cy),
      Offset(startX + totalWidth - diameter / 2.0, cy),
      stroke(soft.withValues(alpha: 0.4), r * 0.045, cap: StrokeCap.round),
    );
    for (var i = 0; i < count; i++) {
      final center = Offset(startX + i * (diameter + gap) + diameter / 2.0, cy);
      if (i < dayIndex - 1) {
        drawMatteCircle(center, diameter / 2.0, accent, shade: 0.1);
      } else if (i == dayIndex - 1) {
        final radius = diameter / 2.0 * (1.0 + 0.1 * breath);
        canvas.drawCircle(
          center,
          radius * 1.55,
          fill(accent.withValues(alpha: 0.22 + 0.18 * breath)),
        );
        drawMatteCircle(center, radius, accent, shade: 0.1);
      } else {
        canvas.drawCircle(
          center,
          diameter / 2.0 - r * 0.02,
          stroke(soft.withValues(alpha: 0.6), r * 0.045),
        );
      }
    }
  }

  void drawSnowCrystal(
    Offset c,
    double r,
    Color color, {
    bool branch = true,
    bool dense = false,
    double spin = 0.0,
  }) {
    final width = r * 0.085;
    {
      turn(spin, c);

      for (var i = 0; i < 6; i++) {
        {
          turn(i * 60.0, c);

          canvas.drawLine(
            Offset(c.dx, c.dy),
            Offset(c.dx, c.dy - r),
            stroke(color, width, cap: StrokeCap.round),
          );
          if (branch) {
            final stops = (dense ? const [0.36, 0.58, 0.8] : const [0.44, 0.7]);
            for (final k in stops) {
              final y = c.dy - r * k;
              final len = r * 0.26 * (1.2 - k);
              canvas.drawLine(
                Offset(c.dx, y),
                Offset(c.dx - len, y - len * 0.72),
                stroke(color, width * 0.72, cap: StrokeCap.round),
              );
              canvas.drawLine(
                Offset(c.dx, y),
                Offset(c.dx + len, y - len * 0.72),
                stroke(color, width * 0.72, cap: StrokeCap.round),
              );
            }
          }
          canvas.restore();
        }
      }
      if (branch) {
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final a = (i * 60.0 - 90.0) * pi / 180.0;
          final p = Offset(c.dx + cos(a) * r * 0.2, c.dy + sin(a) * r * 0.2);
          if (i == 0) {
            hex.moveTo(p.dx, p.dy);
          } else {
            hex.lineTo(p.dx, p.dy);
          }
        }
        hex.close();
        canvas.drawPath(
          hex,
          stroke(
            color.withValues(alpha: color.a * 0.75),
            width * 0.6,
            join: StrokeJoin.round,
          ),
        );
      }
      canvas.restore();
    }
  }

  void drawDrop(Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..cubicTo(
        c.dx + r * 0.78,
        c.dy - r * 0.05,
        c.dx + r * 0.62,
        c.dy + r * 0.78,
        c.dx,
        c.dy + r * 0.78,
      )
      ..cubicTo(
        c.dx - r * 0.62,
        c.dy + r * 0.78,
        c.dx - r * 0.78,
        c.dy - r * 0.05,
        c.dx,
        c.dy - r,
      )
      ..close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          color,
          Offset(c.dx - r * 0.8, c.dy - r),
          Size(r * 1.6, r * 1.8),
          shade: 0.1,
          lift: 0.06,
        ),
      ),
    );
    canvas.drawArc(
      Offset(c.dx - r * 0.42, c.dy - r * 0.12) & Size(r * 0.84, r * 0.84),
      (20.0) * _degree,
      (70.0) * _degree,
      false,
      stroke(
        color.mixWith(_black, 0.18).withValues(alpha: 0.4 * color.a),
        r * 0.07,
        cap: StrokeCap.round,
      ),
    );
  }

  void drawSun(
    Offset c,
    double r,
    Color core,
    Color ray,
    int rays,
    double rayLen, {
    double spin = 0.0,
  }) {
    {
      turn(spin, c);

      for (var i = 0; i < rays; i++) {
        {
          turn(i * 360.0 / rays, c);

          final len = (i % 2 == 0 ? rayLen : rayLen * 0.62);
          canvas.drawLine(
            Offset(c.dx, c.dy - r * 0.72),
            Offset(c.dx, c.dy - r * (0.72 + len)),
            stroke(ray, r * 0.085, cap: StrokeCap.round),
          );
          canvas.restore();
        }
      }
      canvas.restore();
    }
    canvas.drawCircle(
      c,
      r * 0.62,
      stroke(ray.withValues(alpha: 0.3), r * 0.035),
    );
    drawMatteCircle(c, r * 0.55, core, shade: 0.1, lift: 0.06);
  }

  void drawBolt(Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx + r * 0.2, c.dy - r * 0.9)
      ..lineTo(c.dx - r * 0.36, c.dy + r * 0.06)
      ..lineTo(c.dx + r * 0.02, c.dy + r * 0.06)
      ..lineTo(c.dx - r * 0.2, c.dy + r * 0.9)
      ..lineTo(c.dx + r * 0.38, c.dy - r * 0.14)
      ..lineTo(c.dx, c.dy - r * 0.14)
      ..close();
    canvas.drawPath(path, stroke(color, r * 0.06, join: StrokeJoin.round));
    canvas.drawPath(path, fill(color));
  }

  void drawSprout(
    Offset c,
    double r,
    Color leaf,
    Color stem, {
    double sway = 0.0,
  }) {
    {
      turn(sway * 4.0, Offset(c.dx, c.dy + r * 0.45));

      canvas.drawLine(
        Offset(c.dx, c.dy + r * 0.45),
        Offset(c.dx, c.dy - r * 0.08),
        stroke(stem, r * 0.07, cap: StrokeCap.round),
      );
      final vein = leaf.mixWith(_black, 0.2).withValues(alpha: 0.55);
      drawLeaf(
        Offset(c.dx, c.dy - r * 0.02),
        r * 0.72,
        leaf,
        -40.0,
        widthRatio: 0.44,
        vein: vein,
      );
      drawLeaf(
        Offset(c.dx, c.dy - r * 0.02),
        r * 0.66,
        leaf.mixWith(_white, 0.18),
        40.0,
        widthRatio: 0.44,
        vein: vein,
      );
      drawLeaf(
        Offset(c.dx, c.dy - r * 0.06),
        r * 0.26,
        leaf.mixWith(_white, 0.3),
        0.0,
        widthRatio: 0.5,
      );
      canvas.restore();
    }
  }
}
