import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/welcome/backdrop.dart';
import 'package:xzitpocket/ui/welcome/motion.dart';
import 'package:xzitpocket/ui/welcome/lights.dart';

void main() {
  test('ripple, wordmark and button use the same Android entrance clock', () {
    for (int i = 0; i <= 220; i++) {
      final t = i / 100;
      final motion = WelcomeMotion(t);
      if (t <= .12) expect(motion.reveal, 0);
      if (t <= .3) expect(motion.logo, 0);
      if (t <= .7) expect(motion.button, 0);
      if (motion.button > 0) {
        expect(motion.reveal, greaterThan(.8));
        expect(motion.logo, greaterThan(.7));
      }
      expect(motion.button, inInclusiveRange(0, 1));
    }
    const end = WelcomeMotion(2.2);
    expect(end.button, closeTo(1, .001));
    expect(end.wave, closeTo(1.2, .0001));
    for (final size in const [
      Size(274, 545),
      Size(390, 844),
      Size(840, 350),
      Size(1200, 1024),
    ]) {
      final logo = end.logoBounds(size, 5);
      expect(logo.left, greaterThan(0));
      expect(logo.right, lessThan(size.width));
      expect(logo.center.dy, closeTo(size.height * .41, .02));
      expect(logo.width, lessThanOrEqualTo(380.1));
    }
  });

  test('the wordmark moves out before the language heading lands', () {
    const start = LanguageMotion(0, false);
    const during = LanguageMotion(210 / 1500, false);
    const ready = LanguageMotion(430 / 1500, false);
    expect(start.logoOpacity, 1);
    expect(during.logoOpacity, inExclusiveRange(0, 1));
    expect(during.logoBlur, greaterThan(0));
    expect(during.logoY, lessThan(-30));
    expect(ready.logoOpacity, 0);
    expect(ready.background, inExclusiveRange(0, 1));
    expect(ready.heading, 1);
    expect(const LanguageMotion(.9, true).logoOpacity, 0);
    expect(const LanguageMotion(.1, true).logoOpacity, 1);
    final lights = WelcomeLights()..update(3, background: 1);
    expect(lights.colors, everyElement(const Color(0xfff7f7f7)));
  });

  test(
    'palette transitions are independent of the number of rendered frames',
    () {
      final full = WelcomeLights();
      final skipped = WelcomeLights();
      for (int i = 0; i <= 600; i++) {
        full.update(i / 30);
        if (i % 130 == 0) {
          skipped.update(i / 30);
          expect(full.colors, orderedEquals(skipped.colors));
          expect(full.positions, orderedEquals(skipped.positions));
        }
      }
      full.update(0);
      expect(full.colors.first, const Color(0xff998fef));
      final initial = List<Color>.of(full.colors);
      final centers = List<Offset>.of(full.positions);
      full.update(3.75);
      expect(full.colors, orderedEquals(initial));
      full.update(9);
      expect(full.colors, isNot(orderedEquals(initial)));
      expect(full.positions, isNot(orderedEquals(centers)));
      full.update(0);
      expect(full.colors, orderedEquals(initial));
      expect(full.positions, orderedEquals(centers));
    },
  );

  testWidgets(
    'no invisible tap target, delayed frames advance the button, reduced motion settles',
    (t) async {
      int taps = 0;
      const target = Key('arrow-tap');
      Widget page({bool reduce = false, String code = 'zh'}) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(800, 600),
            disableAnimations: reduce,
          ),
          child: WelcomeBackdrop(
            label: 'Nexio',
            code: code,
            diameter: 96,
            buttonBottom: 100,
            button: GestureDetector(
              key: target,
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.square(dimension: 96),
            ),
          ),
        ),
      );
      await t.pumpWidget(page());
      await t.pump();
      await t.tapAt(t.getCenter(find.byKey(target)));
      expect(taps, 0);
      await t.pump(const Duration(milliseconds: 2000));
      await t.tap(find.byKey(target));
      expect(taps, 1);
      await t.pumpWidget(page(reduce: true, code: 'hk'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(target));
      expect(taps, 2);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(page(reduce: true, code: 'jp'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(target));
      expect(taps, 3);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
