import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/agenda_marks.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/ui/schedule_menu.dart';
import 'package:xzitpocket/ui/special_band.dart';
import 'package:xzitpocket/ui/today.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/timeline_axis.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'tickets punch through the paper, ordinary events have a 3 dp stripe, timeline draws a rail',
    (tester) async {
      await Strings.load();
      final key = GlobalKey();
      const green = Color(0xff00ff00);
      const red = Color(0xffff0000);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: const ColoredBox(
                  color: green,
                  child: SizedBox(
                    width: 164,
                    height: 96,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 8,
                          top: 8,
                          child: ExamTicket(tint: red),
                        ),
                        Positioned(
                          left: 8,
                          top: 32,
                          child: ExamTicket(tint: red, compact: true),
                        ),
                        Positioned(
                          left: 8,
                          top: 52,
                          width: 48,
                          height: 36,
                          child: AgendaStripe(
                            color: red,
                            child: ColoredBox(color: green),
                          ),
                        ),
                        Positioned(
                          left: 64,
                          top: 0,
                          width: 100,
                          height: 96,
                          child: ColoredBox(
                            color: Colors.white,
                            child: TimelineAxis(
                              rail: 36,
                              hour: 4,
                              ink: Colors.black,
                              dark: false,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final surface =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      const scale = 4;
      final image = await surface.toImage(pixelRatio: scale.toDouble());
      addTearDown(image.dispose);
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      int channel(double x, double y, int c) => bytes.getUint8(
        ((y * scale).floor() * image.width + (x * scale).floor()) * 4 + c,
      );
      for (final (width, center) in [(40.0, 17.0), (30.0, 39.0)]) {
        for (final side in [8.0, 8.0 + width]) {
          final sign = side == 8 ? 1 : -1;
          expect(
            channel(side + sign * .6, center, 1),
            greaterThan(180),
            reason: 'missing notch',
          );
          expect(
            channel(side + sign * 2, center - 4, 0),
            greaterThan(180),
            reason: 'paper clipped to text bounds',
          );
        }
        int reveal = 0;
        for (double y = center - 4; y < center + 4; y += .5) {
          for (double x = 14; x < 8 + width - 6; x += .5) {
            if (channel(x, y, 1) > 160) reveal++;
          }
        }
        expect(
          reveal,
          greaterThan(15),
          reason: 'ticket letters must reveal the green backing',
        );
      }
      expect(channel(8.5, 66, 0), greaterThan(235));
      expect(channel(10.5, 66, 0), greaterThan(235));
      expect(channel(11.5, 66, 1), greaterThan(235));
      expect(channel(100, 42, 0), inInclusiveRange(207, 238));
      expect(channel(101, 42, 0), greaterThan(248));
      expect(channel(132, 48, 0), inInclusiveRange(237, 249));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'course light follows the reading direction and stays soft on light backgrounds',
    (t) async {
      final key = GlobalKey();
      const rows = [
        (Brightness.dark, TextDirection.ltr),
        (Brightness.dark, TextDirection.rtl),
        (Brightness.light, TextDirection.ltr),
        (Brightness.light, TextDirection.rtl),
      ];
      await t.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: MediaQuery(
              data: const MediaQueryData(devicePixelRatio: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (mode, direction) in rows)
                    Theme(
                      data: nexioTheme(brightness: mode),
                      child: Directionality(
                        textDirection: direction,
                        child: ColoredBox(
                          color: mode == Brightness.dark
                              ? Colors.black
                              : Colors.white,
                          child: const SizedBox(
                            width: 240,
                            height: 80,
                            child: Center(
                              child: NexioProgressBar(
                                progress: .65,
                                color: Color(0xff007aff),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final surface =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await surface.toImage();
      addTearDown(image.dispose);
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final darkBeams = <TextDirection, int>{};
      for (final (row, (mode, direction)) in rows.indexed) {
        int blue(int x, int y) {
          final px = direction == TextDirection.ltr ? x : 239 - x;
          final i = ((row * 80 + 40 + y) * image.width + px) * 4;
          return data.getUint8(i + 2) - data.getUint8(i);
        }

        expect(blue(24, 0), greaterThan(180), reason: 'filled rail $direction');
        expect(blue(194, 0), lessThan(6), reason: 'empty rail $direction');
        expect(blue(126, -6), greaterThan(8), reason: 'upper light $direction');
        expect(blue(126, 6), greaterThan(8), reason: 'lower light $direction');
        expect(blue(186, -6), lessThan(4), reason: 'past the head $direction');
        if (mode == Brightness.dark) {
          darkBeams[direction] = blue(126, -6);
        } else {
          expect(
            blue(126, -6) / darkBeams[direction]!,
            closeTo(.24, .05),
            reason: 'light-mode glow must be 24 percent of the dark glow',
          );
        }
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'the same agenda and exam render in the week, Today and its scrolling timeline',
    (t) async {
      await Strings.load();
      final date = DateTime(2026, 12, 21);
      final model = AppModel(
        persistent: false,
        clock: () => date.at(650),
        preferences: {
          'onboarded': true,
          'weather': false,
          'haptic': false,
          'language': 0,
        },
      );
      addTearDown(model.dispose);
      model.schedule
        ..start = date
        ..routine = Routine({
          'specialBlocks': [
            {
              'name': '晨读',
              'startTime': '07:00',
              'endTime': '07:30',
              'items': [
                {'id': 2, 'name': '英语角', 'startDay': 1, 'endDay': 3},
              ],
            },
          ],
        });
      model.library.agenda.addAll([
        Agenda(
          title: '读书会',
          date: date,
          span: const Span(600, 660),
          color: 0xff00b180,
          note: '带笔记本',
          room: '图书馆',
        ),
        Agenda(
          title: '高等数学',
          date: date,
          span: const Span(670, 770),
          color: 0xffff6248,
          seat: '15',
          room: 'A101',
        ),
      ]);
      await t.pumpWidget(NexioApp(model: model));
      await t.pumpAndSettle();
      Finder inWeek(Finder item) => find.descendant(
        of: find.byWidgetPredicate((w) => w is WeekBoard && w.week == 1),
        matching: item,
      );
      expect(inWeek(find.byType(SpecialBand)), findsOneWidget);
      expect(inWeek(find.text('英语角')), findsOneWidget);
      final exam = inWeek(
        find.byWidgetPredicate(
          (w) => w is ScheduleCard && w.block.first.title == '高等数学',
        ),
      );
      final slot = t.getRect(exam);
      final lunch = t.getCenter(inWeek(find.text('午休')));
      expect(lunch.dy, inExclusiveRange(slot.top, slot.bottom));
      expect(inWeek(find.byType(ExamTicket)), findsOneWidget);
      expect(inWeek(find.byType(AgendaStripe)), findsOneWidget);
      final today = find.descendant(
        of: find.byType(NexioBar),
        matching: find.text('今日'),
      );
      await t.tap(today);
      await t.pumpAndSettle();
      Finder inToday(Finder item) => find.descendant(
        of: find.byWidgetPredicate((w) => w is TodayBody && w.date == date),
        matching: item,
      );
      expect(inToday(find.text('今天有 1 场考试')), findsOneWidget);
      expect(inToday(find.byType(AgendaStripe)), findsOneWidget);
      // Both the countdown and the list show the next exam.
      expect(inToday(find.byType(ExamTicket)), findsNWidgets(2));
      expect(inToday(find.text('A101 座位 15')), findsNWidgets(2));
      ScheduleMenu.selectView(model, false, true);
      await t.pumpAndSettle();
      expect(inToday(find.byType(TimelineAxis)), findsOneWidget);
      expect(inToday(find.byType(TimelineNow)), findsOneWidget);
      final view = inToday(find.byKey(const ValueKey('day-timeline')));
      Finder onAxis(Type type) =>
          find.descendant(of: view, matching: find.byType(type));
      expect(onAxis(AgendaStripe), findsOneWidget);
      expect(onAxis(ExamTicket), findsOneWidget);
      final heading = inToday(find.text('今天有 1 场考试'));
      final top = t.getTopLeft(heading);
      final current = t.getTopLeft(inToday(find.byType(TimelineNow)));
      final bounds = t.getRect(view);
      await t.dragFrom(
        bounds.centerLeft + const Offset(18, 0),
        const Offset(0, -98),
      );
      await t.pumpAndSettle();
      expect(t.getTopLeft(heading), top);
      expect(
        t.getTopLeft(inToday(find.byType(TimelineNow))).dy,
        lessThan(current.dy - 30),
      );
      expect(find.byKey(const ValueKey('pending-slot')), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
