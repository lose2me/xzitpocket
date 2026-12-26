part of 'art.dart';

extension _SolarTerms on _Illustration {
  void drawSolarTermMotif(
    DayMotif decor,
    Offset c,
    double r,
    _Palette p,
    _Motion m,
  ) {
    switch (decor) {
      case DayMotif.termXiaohan:
        drawSnowCrystal(
          c + Offset(-r * 0.12, -r * 0.05),
          r * 0.66,
          p.accent,
          spin: m.spin,
        );
        drawSnowCrystal(
          c + Offset(r * 0.55, r * 0.55),
          r * 0.26,
          p.overlay,
          branch: false,
          spin: -m.spin,
        );

      case DayMotif.termDahan:
        drawSnowCrystal(c, r * 0.9, p.accent, dense: true, spin: m.spin);
        drawSnowCrystal(
          c + Offset(-r * 0.85, r * 0.7),
          r * 0.22,
          p.overlay,
          branch: false,
          spin: m.spin,
        );
        drawSnowCrystal(
          c + Offset(r * 0.85, -r * 0.7),
          r * 0.2,
          p.overlay,
          branch: false,
          spin: -m.spin,
        );

      case DayMotif.termLichun:
        drawSprout(
          c + Offset(-r * 0.15, r * 0.15),
          r * 1.0,
          p.accent,
          p.accent.mixWith(_black, 0.2),
          sway: m.sway,
        );
        final twig = Path()
          ..moveTo(c.dx + r * 0.95, c.dy + r * 0.6)
          ..cubicTo(
            c.dx + r * 0.85,
            c.dy + r * 0.2,
            c.dx + r * 0.75,
            c.dy - r * 0.1,
            c.dx + r * 0.62,
            c.dy - r * 0.42,
          );
        canvas.drawPath(
          twig,
          stroke(
            p.accent.mixWith(_black, 0.25),
            r * 0.06,
            cap: StrokeCap.round,
          ),
        );
        drawLeaf(
          Offset(c.dx + r * 0.62, c.dy - r * 0.4),
          r * 0.34,
          p.accent2,
          -14.0,
          widthRatio: 0.62,
          vein: p.accent2.mixWith(_black, 0.2).withValues(alpha: 0.5),
          sideVeins: 0,
        );

      case DayMotif.termYushui:
        for (final (i, (dx, dy)) in const [
          (-0.5, 0.1),
          (0.1, -0.25),
          (0.6, 0.35),
        ].indexed) {
          final local = (m.progress + i * 0.37) % 1.0;
          final alpha = loopEnvelope(local, fadeIn: 0.2, fadeOut: 0.35);
          if (alpha > 0.01) {
            drawDrop(
              c + Offset(dx * r, dy * r - r * 0.5 + local * r * 0.9),
              r * (0.24 + 0.06 * i),
              p.accent.withValues(alpha: alpha),
            );
          }
        }

      case DayMotif.termJingzhe:
        drawCloud(c + Offset(0.0, -r * 0.3), r * 0.78, p.accent2);
        drawBolt(
          c + Offset(r * 0.05, r * 0.42),
          r * 0.68,
          p.accent.withValues(alpha: 0.5 + 0.5 * m.breath),
        );
        for (final (i, dx) in const [-0.62, 0.66].indexed) {
          final local = (m.progress2 + i * 0.5) % 1.0;
          final alpha = loopEnvelope(local, fadeIn: 0.2, fadeOut: 0.4);
          if (alpha > 0.01) {
            final start = Offset(
              c.dx + dx * r,
              c.dy + r * (0.05 + local * 0.5),
            );
            canvas.drawLine(
              start,
              Offset(start.dx - r * 0.05, start.dy + r * 0.22),
              stroke(
                p.overlay.withValues(alpha: alpha * 0.8),
                r * 0.045,
                cap: StrokeCap.round,
              ),
            );
          }
        }

      case DayMotif.termChunfen:
        drawKite(c, r, p.accent, p.accent2, m.sway);
      case DayMotif.termGuyu:
        drawRain(c, r, p.overlay, m.progress2, count: 5);
        final vein = p.accent.mixWith(_black, 0.2).withValues(alpha: 0.55);
        drawLeaf(
          c + Offset(-r * 0.05, r * 0.6),
          r * 0.92,
          p.accent,
          -30.0,
          widthRatio: 0.42,
          vein: vein,
        );
        drawLeaf(
          c + Offset(-r * 0.05, r * 0.6),
          r * 0.82,
          p.accent.mixWith(_white, 0.18),
          32.0,
          widthRatio: 0.42,
          vein: vein,
        );

      case DayMotif.termLixia:
        drawLotus(c, r, p.accent, p.accent2, m.sway);
      case DayMotif.termXiaoman:
        drawGrainEar(c, r, p.accent, p.accent2, null, m.sway);
      case DayMotif.termMangzhong:
        drawGrainEar(
          c,
          r,
          p.accent,
          p.accent2,
          p.accent.mixWith(_white, 0.35),
          m.sway,
        );
      case DayMotif.termXiazhi:
        drawSun(c, r * 0.95, p.accent, p.accent2, 12, 0.34, spin: m.spin);
      case DayMotif.termXiaoshu:
        drawWatermelon(
          c + Offset(0.0, -r * 0.15),
          r * 0.95,
          p.accent,
          p.accent2,
          const Color(0xFF3B2A20),
        );
      case DayMotif.termDashu:
        drawSun(
          c + Offset(0.0, -r * 0.2),
          r * 0.7,
          p.accent,
          p.accent2,
          8,
          0.3,
          spin: m.spin,
        );
        drawHeatWaves(c + Offset(0.0, r * 0.45), r, p.accent2, m.sway);

      case DayMotif.termLiqiu:
        drawFallingLeaf(c, r, p.accent, p.accent2, m.progress);
      case DayMotif.termChushu:
        drawFan(c, r, p.accent, p.accent2, m.sway);
      case DayMotif.termBailu:
        drawDew(c, r, p.accent, p.overlay, m.breath);
      case DayMotif.termQiufen:
        drawEquinox(c, r, p.accent, p.accent2, m.breath);
      case DayMotif.termHanlu:
        drawGeese(c, r, p.accent, m);
      case DayMotif.termShuangjiang:
        drawFrostLeaf(c, r, p.accent, p.overlay, m.breath);
      case DayMotif.termLidong:
        drawIcicles(c, r, p.accent, 0.0);
        drawSnowCrystal(
          c + Offset(r * 0.2, r * 0.5),
          r * 0.3,
          p.overlay,
          branch: false,
          spin: m.spin,
        );

      case DayMotif.termXiaoxue:
        for (final (i, (dx, dy)) in const [
          (-0.7, 0.0),
          (0.1, -0.3),
          (0.75, 0.35),
        ].indexed) {
          final local = (m.progress + i * 0.33) % 1.0;
          final alpha = loopEnvelope(local, fadeIn: 0.2, fadeOut: 0.35);
          if (alpha > 0.01) {
            drawSnowCrystal(
              c + Offset(dx * r, dy * r - r * 0.5 + local * r * 0.9),
              r * (0.2 + 0.05 * i),
              p.accent.withValues(alpha: alpha),
              branch: false,
              spin: m.spin + i * 30.0,
            );
          }
        }

      case DayMotif.termDaxue:
        drawSnowCrystal(
          c + Offset(-r * 0.1, -r * 0.1),
          r * 0.8,
          p.accent,
          dense: true,
          spin: m.spin,
        );
        drawSnowCrystal(
          c + Offset(r * 0.75, r * 0.6),
          r * 0.28,
          p.overlay,
          branch: false,
          spin: -m.spin,
        );
        drawSnowCrystal(
          c + Offset(-r * 0.8, r * 0.65),
          r * 0.22,
          p.overlay,
          branch: false,
          spin: m.spin,
        );

      case DayMotif.termDongzhi:
        drawBowl(c, r, p.accent, p.accent2, phase: m.progress);
        for (final (i, dx) in const [-0.42, 0.0, 0.42].indexed) {
          final lift = (i == 1 ? r * 0.06 : 0.0);
          drawMatteCircle(
            Offset(c.dx + dx * r, c.dy - r * 0.04 - lift),
            r * 0.2,
            _white,
            shade: 0.1,
            lift: 0.0,
          );
        }

      default:
        return;
    }
  }

  void drawGrainEar(
    Offset c,
    double r,
    Color grain,
    Color stalk,
    Color? awn,
    double sway,
  ) {
    final crease = grain.mixWith(_black, 0.2).withValues(alpha: 0.45);
    {
      turn(sway * 4.0, Offset(c.dx, c.dy + r * 0.95));

      canvas.drawLine(
        Offset(c.dx, c.dy + r * 0.95),
        Offset(c.dx, c.dy - r * 0.25),
        stroke(stalk, r * 0.07, cap: StrokeCap.round),
      );
      drawLeaf(
        Offset(c.dx, c.dy + r * 0.82),
        r * 0.6,
        stalk,
        -58.0,
        widthRatio: 0.22,
      );
      drawLeaf(
        Offset(c.dx, c.dy + r * 0.74),
        r * 0.55,
        stalk.mixWith(_white, 0.15),
        52.0,
        widthRatio: 0.22,
      );
      for (var i = 0; i < 4; i++) {
        final y = c.dy + r * 0.5 - i * r * 0.3;
        for (final side in const [-1.0, 1.0]) {
          final gc = Offset(c.dx + side * r * 0.16, y);
          drawLeaf(
            gc,
            r * 0.44,
            grain,
            side * 34.0,
            widthRatio: 0.5,
            vein: crease,
            sideVeins: 0,
          );
          if (awn case final it?) {
            final rad = side * 34.0 * pi / 180.0;
            final dir = Offset(sin(rad), -cos(rad));
            final tip = gc + dir * r * 0.44;
            canvas.drawLine(
              tip,
              tip + dir * r * 0.4,
              stroke(it, r * 0.03, cap: StrokeCap.round),
            );
          }
        }
      }
      final top = Offset(c.dx, c.dy - r * 0.52);
      drawLeaf(
        top,
        r * 0.42,
        grain,
        0.0,
        widthRatio: 0.5,
        vein: crease,
        sideVeins: 0,
      );
      if (awn case final it?) {
        canvas.drawLine(
          Offset(top.dx, top.dy - r * 0.42),
          Offset(top.dx, top.dy - r * 0.82),
          stroke(it, r * 0.03, cap: StrokeCap.round),
        );
      }
      canvas.restore();
    }
  }

  void drawLotus(Offset c, double r, Color petal, Color pad, double sway) {
    final padTopLeft = Offset(c.dx - r * 0.95, c.dy + r * 0.28);
    final padSize = Size(r * 1.9, r * 0.52);
    drawMatteOval(padTopLeft, padSize, pad, shade: 0.12, lift: 0.05);
    final padShade = pad.mixWith(_black, 0.22).withValues(alpha: 0.4);
    final padCenter = Offset(c.dx, c.dy + r * 0.54);
    for (final deg in const [-155.0, -120.0, -60.0, -25.0]) {
      final a = deg * pi / 180.0;
      canvas.drawLine(
        padCenter,
        Offset(
          padCenter.dx + cos(a) * r * 0.86,
          padCenter.dy + sin(a) * r * 0.22,
        ),
        stroke(padShade, r * 0.028, cap: StrokeCap.round),
      );
    }
    {
      turn(sway * 3.0, Offset(c.dx, c.dy + r * 0.5));

      final base = Offset(c.dx, c.dy + r * 0.5);
      final vein = petal.mixWith(_black, 0.18).withValues(alpha: 0.4);
      drawLeaf(
        base,
        r * 1.0,
        petal.mixWith(_white, 0.26),
        -34.0,
        widthRatio: 0.44,
        vein: vein,
      );
      drawLeaf(
        base,
        r * 1.0,
        petal.mixWith(_white, 0.26),
        34.0,
        widthRatio: 0.44,
        vein: vein,
      );
      drawLeaf(
        base,
        r * 0.86,
        petal.mixWith(_white, 0.12),
        -17.0,
        widthRatio: 0.42,
        vein: vein,
      );
      drawLeaf(
        base,
        r * 0.86,
        petal.mixWith(_white, 0.12),
        17.0,
        widthRatio: 0.42,
        vein: vein,
      );
      drawLeaf(base, r * 1.12, petal, 0.0, widthRatio: 0.4, vein: vein);
      canvas.restore();
    }
  }

  void drawKite(Offset c, double r, Color body, Color tail, double drift) {
    final k = c + Offset(drift * r * 0.08, -drift * r * 0.05);
    final top = Offset(k.dx, k.dy - r * 0.95);
    final right = Offset(k.dx + r * 0.58, k.dy - r * 0.2);
    final bottom = Offset(k.dx, k.dy + r * 0.5);
    final left = Offset(k.dx - r * 0.58, k.dy - r * 0.2);
    final path = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(left.dx, left.dy)
      ..close();
    canvas.drawPath(path, stroke(body, r * 0.12, join: StrokeJoin.round));
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          body,
          Offset(k.dx - r * 0.6, k.dy - r * 0.95),
          Size(r * 1.2, r * 1.45),
          shade: 0.1,
          lift: 0.06,
        ),
      ),
    );
    final spar = body.mixWith(_black, 0.22).withValues(alpha: 0.55);
    canvas.drawLine(top, bottom, stroke(spar, r * 0.035, cap: StrokeCap.round));
    canvas.drawLine(left, right, stroke(spar, r * 0.035, cap: StrokeCap.round));
    final tailPath = Path()
      ..moveTo(bottom.dx, bottom.dy)
      ..cubicTo(
        k.dx + r * 0.3,
        k.dy + r * 0.68,
        k.dx - r * 0.3 - drift * r * 0.1,
        k.dy + r * 0.84,
        k.dx + drift * r * 0.2,
        k.dy + r * 1.0,
      );
    canvas.drawPath(tailPath, stroke(tail, r * 0.05, cap: StrokeCap.round));
    final bow = Offset(k.dx + drift * r * 0.06, k.dy + r * 0.74);
    drawLeaf(bow, r * 0.17, tail, -68.0, widthRatio: 0.72);
    drawLeaf(bow, r * 0.17, tail, 68.0, widthRatio: 0.72);
  }

  void drawWatermelon(Offset c, double r, Color flesh, Color rind, Color seed) {
    canvas.drawArc(
      Offset(c.dx - r, c.dy - r) & Size(r * 2.0, r * 2.0),
      (0.0) * _degree,
      (180.0) * _degree,
      true,
      fill(rind),
    );
    canvas.drawArc(
      Offset(c.dx - r * 0.93, c.dy - r * 0.93) & Size(r * 1.86, r * 1.86),
      (0.0) * _degree,
      (180.0) * _degree,
      true,
      fill(rind.mixWith(_white, 0.55)),
    );
    canvas.drawArc(
      Offset(c.dx - r * 0.85, c.dy - r * 0.85) & Size(r * 1.7, r * 1.7),
      (0.0) * _degree,
      (180.0) * _degree,
      true,
      fill(flesh),
    );
    for (final (dx, dy) in const [
      (-0.45, 0.3),
      (0.0, 0.42),
      (0.45, 0.3),
      (-0.22, 0.62),
      (0.22, 0.62),
    ]) {
      drawLeaf(
        Offset(c.dx + dx * r, c.dy + dy * r),
        r * 0.16,
        seed,
        0.0,
        widthRatio: 0.6,
      );
    }
  }

  void drawHeatWaves(Offset c, double r, Color color, double drift) {
    for (var i = 0; i <= 2; i++) {
      final y = c.dy + i * r * 0.22 + drift * r * 0.03;
      final half = r * (0.72 - i * 0.1);
      final path = Path()
        ..moveTo(c.dx - half, y)
        ..cubicTo(
          c.dx - half * 0.5,
          y - r * 0.16,
          c.dx - half * 0.1,
          y + r * 0.16,
          c.dx + half * 0.4,
          y,
        )
        ..cubicTo(
          c.dx + half * 0.7,
          y - r * 0.12,
          c.dx + half * 0.85,
          y - r * 0.04,
          c.dx + half,
          y,
        );
      canvas.drawPath(
        path,
        stroke(
          color.withValues(alpha: 0.7 - i * 0.18),
          r * 0.06,
          cap: StrokeCap.round,
        ),
      );
    }
  }

  void drawFallingLeaf(
    Offset c,
    double r,
    Color color,
    Color vein,
    double phase,
  ) {
    for (final (offset, scale, xBias) in const [
      (0.0, 1.0, -0.12),
      (0.5, 0.64, 0.36),
    ]) {
      final local = (phase + offset) % 1.0;
      final alpha = loopEnvelope(local, fadeIn: 0.18, fadeOut: 0.28);
      if (alpha <= 0.01) {
        continue;
      }
      final x = c.dx + xBias * r + sin(local * 2.0 * pi) * r * 0.16;
      final y = c.dy - r * 0.5 + local * r * 0.9;
      drawLeaf(
        Offset(x, y + r * 0.35 * scale),
        r * 0.7 * scale,
        color.withValues(alpha: alpha),
        20.0 + local * 360.0 + (1.0 - scale) * 60.0,
        widthRatio: 0.5,
        vein: vein.withValues(alpha: alpha * 0.6),
        sideVeins: 2,
      );
    }
  }

  void drawFan(Offset c, double r, Color paper, Color rib, double open) {
    final pivot = Offset(c.dx, c.dy + r * 0.78);
    final sweep = 108.0 + open * 22.0;
    final start = -90.0 - sweep / 2.0;
    final outer = r;
    final inner = r * 0.42;
    final path = Path()
      ..arcTo(
        Rect.fromLTRB(
          pivot.dx - outer,
          pivot.dy - outer,
          pivot.dx + outer,
          pivot.dy + outer,
        ),
        (start) * _degree,
        (sweep) * _degree,
        true,
      )
      ..arcTo(
        Rect.fromLTRB(
          pivot.dx - inner,
          pivot.dy - inner,
          pivot.dx + inner,
          pivot.dy + inner,
        ),
        (start + sweep) * _degree,
        (-sweep) * _degree,
        false,
      )
      ..close();
    canvas.drawPath(
      path,
      gradient(
        matteBrush(
          paper,
          Offset(c.dx - r, c.dy - r * 0.9),
          Size(r * 2.0, r * 1.7),
          shade: 0.1,
          lift: 0.06,
        ),
      ),
    );
    for (var i = 0; i <= 4; i++) {
      final angle = (start + sweep * i / 4.0) * pi / 180.0;
      canvas.drawLine(
        Offset(
          pivot.dx + cos(angle) * inner * 0.6,
          pivot.dy + sin(angle) * inner * 0.6,
        ),
        Offset(
          pivot.dx + cos(angle) * outer * 0.97,
          pivot.dy + sin(angle) * outer * 0.97,
        ),
        stroke(rib.withValues(alpha: 0.55), r * 0.032, cap: StrokeCap.round),
      );
    }
    canvas.drawArc(
      Offset(pivot.dx - outer, pivot.dy - outer) &
          Size(outer * 2.0, outer * 2.0),
      (start) * _degree,
      (sweep) * _degree,
      false,
      stroke(rib.withValues(alpha: 0.5), r * 0.035, cap: StrokeCap.round),
    );
    canvas.drawCircle(pivot, r * 0.07, fill(rib));
    canvas.drawLine(
      pivot,
      Offset(pivot.dx - r * 0.12, pivot.dy + r * 0.16),
      stroke(rib.withValues(alpha: 0.7), r * 0.045, cap: StrokeCap.round),
    );
    canvas.drawLine(
      pivot,
      Offset(pivot.dx + r * 0.12, pivot.dy + r * 0.16),
      stroke(rib.withValues(alpha: 0.7), r * 0.045, cap: StrokeCap.round),
    );
  }

  void drawDew(Offset c, double r, Color blade, Color dew, double glint) {
    {
      turn(-18.0, c);

      drawLeaf(
        Offset(c.dx - r * 0.95, c.dy + r * 0.12),
        r * 1.95,
        blade,
        90.0,
        widthRatio: 0.26,
        vein: blade.mixWith(_black, 0.2).withValues(alpha: 0.5),
        sideVeins: 0,
      );
      for (final (i, dx) in const [-0.45, 0.1, 0.55].indexed) {
        final rr = r * (0.15 + 0.05 * i);
        final center = Offset(c.dx + dx * r, c.dy - rr * 0.35);
        canvas.drawArc(
          Offset(center.dx - rr * 1.1, center.dy - rr * 0.9) &
              Size(rr * 2.2, rr * 2.2),
          (20.0) * _degree,
          (140.0) * _degree,
          false,
          stroke(
            blade.mixWith(_black, 0.25).withValues(alpha: 0.35),
            rr * 0.18,
            cap: StrokeCap.round,
          ),
        );
        drawMatteCircle(
          center,
          rr,
          dew.withValues(alpha: 0.92),
          shade: 0.08,
          lift: 0.06 + 0.06 * glint,
        );
      }
      canvas.restore();
    }
  }

  void drawEquinox(Offset c, double r, Color sun, Color night, double twinkle) {
    final rr = r * 0.72;
    final topLeft = Offset(c.dx - rr, c.dy - rr);
    final size = Size(rr * 2.0, rr * 2.0);
    canvas.drawArc(
      topLeft & size,
      (90.0) * _degree,
      (180.0) * _degree,
      true,
      gradient(matteBrush(sun, topLeft, size, shade: 0.1, lift: 0.06)),
    );
    canvas.drawArc(
      topLeft & size,
      (-90.0) * _degree,
      (180.0) * _degree,
      true,
      gradient(matteBrush(night, topLeft, size, shade: 0.12, lift: 0.05)),
    );
    canvas.drawLine(
      Offset(c.dx, c.dy - rr),
      Offset(c.dx, c.dy + rr),
      stroke(_white.withValues(alpha: 0.35), r * 0.03, cap: StrokeCap.round),
    );
    for (var i = 0; i < 5; i++) {
      final angle = (180.0 - 40.0 + i * 20.0) * pi / 180.0;
      canvas.drawLine(
        Offset(c.dx + cos(angle) * rr * 1.12, c.dy + sin(angle) * rr * 1.12),
        Offset(c.dx + cos(angle) * rr * 1.34, c.dy + sin(angle) * rr * 1.34),
        stroke(sun, r * 0.07, cap: StrokeCap.round),
      );
    }
    drawSparkle(
      c + Offset(rr * 0.42, -rr * 0.3),
      r * 0.13 * (0.85 + 0.3 * twinkle),
      _white.withValues(alpha: 0.9),
    );
    drawSparkle(
      c + Offset(rr * 0.25, rr * 0.32),
      r * 0.09 * (0.85 + 0.3 * (1.0 - twinkle)),
      _white.withValues(alpha: 0.75),
    );
  }

  void drawGeese(Offset c, double r, Color color, _Motion m) {
    final base = c + Offset(-r * 0.12 + m.sway * r * 0.1, -m.sway * r * 0.05);
    for (final (i, (dx, dy)) in const [
      (0.0, 0.0),
      (-0.36, 0.3),
      (0.36, 0.3),
      (-0.72, 0.6),
      (0.72, 0.6),
    ].indexed) {
      final g = base + Offset(dx * r, dy * r - r * 0.35);
      final w = r * 0.2;
      final flap = sin(m.progress * 6.0 * pi + i * 1.1);
      final tipY = g.dy - w * (0.5 + 0.22 * flap);
      final path = Path()
        ..moveTo(g.dx - w, tipY)
        ..cubicTo(
          g.dx - w * 0.6,
          g.dy - w * 0.9,
          g.dx - w * 0.2,
          g.dy - w * 0.6,
          g.dx,
          g.dy,
        )
        ..cubicTo(
          g.dx + w * 0.2,
          g.dy - w * 0.6,
          g.dx + w * 0.6,
          g.dy - w * 0.9,
          g.dx + w,
          tipY,
        );
      canvas.drawPath(path, stroke(color, r * 0.055, cap: StrokeCap.round));
      canvas.drawCircle(Offset(g.dx, g.dy), r * 0.045, fill(color));
    }
  }

  void drawFrostLeaf(
    Offset c,
    double r,
    Color leaf,
    Color frost,
    double glint,
  ) {
    drawLeaf(
      c + Offset(0.0, r * 0.5),
      r * 1.3,
      leaf,
      18.0,
      widthRatio: 0.52,
      vein: leaf.mixWith(_black, 0.22).withValues(alpha: 0.55),
      sideVeins: 3,
    );
    for (final (i, (dx, dy)) in const [
      (-0.7, -0.5),
      (0.55, -0.7),
      (0.8, 0.1),
      (-0.45, 0.35),
    ].indexed) {
      final size = r * (0.13 + 0.04 * (i % 2)) * (0.8 + 0.4 * glint);
      drawSparkle(
        c + Offset(dx * r, dy * r),
        size,
        frost.withValues(alpha: 0.55 + 0.4 * glint),
      );
    }
  }

  void drawIcicles(Offset c, double r, Color color, double top) {
    for (final (dx, length) in const [
      (-1.1, 0.45),
      (-0.75, 0.85),
      (-0.35, 0.6),
      (0.05, 0.95),
      (0.4, 0.5),
    ]) {
      final x = c.dx + dx * r;
      final half = r * 0.13;
      final path = Path()
        ..moveTo(x - half, top)
        ..lineTo(x + half, top)
        ..lineTo(x, top + r * length)
        ..close();
      canvas.drawPath(path, fill(color));
      canvas.drawLine(
        Offset(x + half * 0.35, top + r * 0.04),
        Offset(x, top + r * length * 0.92),
        stroke(
          color.mixWith(_black, 0.2).withValues(alpha: 0.4),
          r * 0.028,
          cap: StrokeCap.round,
        ),
      );
    }
  }
}
