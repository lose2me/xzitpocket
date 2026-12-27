import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/day_calendar.dart';
import 'package:xzitpocket/ui/briefing/art.dart';

void main() {
  Widget art(List<DayMotif> motifs, {bool dark = false, bool active = true}) =>
      SizedBox(
        width: 144,
        height: 80,
        child: BriefingArt(
          motifs: motifs,
          dark: dark,
          day: 3,
          total: 7,
          active: active,
        ),
      );

  testWidgets('the winter solstice halo fades to the wash without a dark rim', (
    t,
  ) async {
    final key = GlobalKey();
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: const Color(0xffffffff),
              child: art([DayMotif.termDongzhi], active: false),
            ),
          ),
        ),
      ),
    );
    final layer = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
    await t.runAsync(() async {
      final image = await layer.toImage();
      final pixels = (await image.toByteData())!;
      image.dispose();
      // The accent blends over the warm white wash outside the bowl.
      final offset = (18 * 144 + 76) * 4;
      expect(pixels.getUint8(offset), closeTo(245, 3));
      expect(pixels.getUint8(offset + 1), closeTo(226, 3));
      expect(pixels.getUint8(offset + 2), closeTo(222, 3));
    });
  });

  testWidgets('all illustrations paint in both themes with a single phase', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 620);
    addTearDown(t.view.reset);
    for (final dark in [false, true]) {
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Wrap(
            textDirection: TextDirection.ltr,
            children: [
              for (final motif in DayMotif.values) art([motif], dark: dark),
            ],
          ),
        ),
      );
      expect(find.byType(BriefingArt), findsNWidgets(65));
      for (final millis in [820, 3500, 7140, 540]) {
        await t.pump(Duration(milliseconds: millis));
        expect(t.takeException(), isNull);
      }
    }
    await t.pumpWidget(const SizedBox.shrink());
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'two observances crossfade, stop offscreen and honor reduced motion',
    (t) async {
      const motifs = [
        DayMotif.holiday,
        DayMotif.termDongzhi,
        DayMotif.teachersDay,
      ];
      Future<void> show({bool active = true, bool reduce = false}) =>
          t.pumpWidget(
            MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: Center(child: art(motifs, active: active)),
            ),
          );
      await show();
      await t.pump(const Duration(milliseconds: 11790));
      expect(t.binding.transientCallbackCount, 1);
      await t.pump(const Duration(milliseconds: 210));
      expect(t.takeException(), isNull);
      await show(active: false);
      expect(t.binding.transientCallbackCount, 0);
      await show();
      expect(t.binding.transientCallbackCount, 1);
      await show(reduce: true);
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
    },
  );
}
