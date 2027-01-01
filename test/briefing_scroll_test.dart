import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/day_calendar.dart';
import 'package:xzitpocket/ui/briefing/art.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/today.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  testWidgets(
    'a cached holiday illustration sleeps out of view and resumes on return',
    (t) async {
      setup(t, const Size(390, 780));
      final model = fixture();
      addTearDown(model.dispose);
      final day = monday.date.addDays(1);
      model.schedule.courses.clear();
      model.library.agenda
        ..clear()
        ..addAll([
          for (var i = 0; i < 12; i++)
            Agenda(
              title: '日程 $i',
              date: day,
              span: Span(480 + 60 * i, 510 + 60 * i),
            ),
        ]);
      await show(t, model, TodayBody(date: day, now: day.at(380)));
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 2));
      final art = find.byType(BriefingArt);
      expect(art, findsOneWidget);
      final state = t.state(art);
      final scroll = t
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final edge = t.getBottomLeft(art).dy;
      expect(t.binding.transientCallbackCount, greaterThan(0));
      scroll.jumpTo(edge + 32);
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      expect(t.state(art), same(state));
      expect(t.getBottomLeft(art).dy, lessThan(0));
      expect(t.binding.transientCallbackCount, 0);
      scroll.jumpTo(edge - 35);
      await t.pump();
      await t.pump(const Duration(milliseconds: 32));
      expect(t.getBottomLeft(art).dy, greaterThan(0));
      expect(t.state(art), same(state));
      expect(t.binding.transientCallbackCount, greaterThan(0));
      await close(t);
    },
  );

  testWidgets(
    'a restored offset uses the illustration bounds inside a short pane',
    (t) async {
      final controller = ScrollController(initialScrollOffset: 100);
      addTearDown(controller.dispose);
      Future<void> pane(double padding, {bool reduce = false}) => t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: Center(
              child: SizedBox(
                width: 260,
                height: 160,
                child: SingleChildScrollView(
                  controller: controller,
                  padding: EdgeInsets.only(top: padding, bottom: 420),
                  child: SizedBox(
                    height: 80,
                    child: BriefingArt(
                      motifs: const [DayMotif.termDongzhi],
                      dark: false,
                      day: 2,
                      total: 7,
                      active: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await pane(12);
      await t.pump(const Duration(milliseconds: 60));
      expect(t.binding.transientCallbackCount, 0);
      await pane(24);
      expect(t.binding.transientCallbackCount, 1);
      await pane(24, reduce: true);
      controller.jumpTo(0);
      await t.pump();
      expect(t.binding.transientCallbackCount, 0);
      await pane(24);
      expect(t.binding.transientCallbackCount, 1);
      controller.jumpTo(140);
      await t.pump();
      expect(t.binding.transientCallbackCount, 0);
      controller.jumpTo(0);
      await t.pumpWidget(const SizedBox());
      expect(t.takeException(), isNull);
      expect(t.binding.transientCallbackCount, 0);
    },
  );
}
