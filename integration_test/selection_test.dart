import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/chrome.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'new lesson marker moves, extends by one lesson and opens the linked wheels',
    (t) async {
      final now = DateTime(2026, 12, 21, 9);
      final model = AppModel(
        persistent: false,
        clock: () => now,
        preferences: {
          'onboarded': true,
          'language': 0,
          'haptic': false,
          'weather': false,
        },
      );
      addTearDown(model.dispose);
      model.schedule.start = now.date;
      await Strings.load();
      await t.pumpWidget(NexioApp(model: model));
      await t.pumpAndSettle();
      final board = find.byType(WeekBoard);
      final bounds = t.getRect(board);
      final marker = find.descendant(
        of: board,
        matching: find.byKey(const ValueKey('pending-slot')),
      );
      final first = find.descendant(of: board, matching: find.text('08:00'));
      final y = t.getCenter(first.first).dy;
      await t.tapAt(Offset(bounds.left + bounds.width * .25, y));
      await t.pumpAndSettle();
      final start = t.getCenter(marker);
      final target = Offset(bounds.left + bounds.width * .76, y);
      final positions = <double>[];
      bool tracking = true;
      // Capture the existing RenderBox, without finder calls during live pumps.
      final box = t.renderObject<RenderBox>(marker);
      void record(Duration _) {
        if (!tracking || !box.attached) return;
        positions.add(box.localToGlobal(box.size.center(Offset.zero)).dx);
        t.binding.addPostFrameCallback(record);
      }

      t.binding.addPostFrameCallback(record);
      await t.tapAt(target);
      await t.pumpAndSettle(const Duration(milliseconds: 24));
      tracking = false;
      final end = t.getCenter(marker);
      expect(end.dx, greaterThan(start.dx + 60));
      if (!MediaQuery.disableAnimationsOf(t.element(board))) {
        expect(
          positions.any((x) => x > start.dx + .1 && x < end.dx - .1),
          isTrue,
          reason: 'No intermediate marker frames',
        );
      }
      await t.drag(marker, Offset(0, t.getSize(marker).height));
      await t.pumpAndSettle();
      final form = t.widget<EntryEditor>(find.byType(EntryEditor));
      expect(form.slot.lesson?.index, 1);
      expect(form.slot.last, 2);
      expect(find.text('第1 - 2节'), findsOneWidget);
      final range = find.text('上课节次');
      await t.ensureVisible(range);
      await t.pumpAndSettle();
      await t.tap(range);
      await t.pumpAndSettle();
      final wheels = find.byType(NexioNumberPicker);
      expect(wheels, findsNWidgets(2));
      final left = t.widget<NexioNumberPicker>(wheels.first).controller;
      final right = t.widget<NexioNumberPicker>(wheels.last).controller;
      left.jumpToValue(4);
      await t.pumpAndSettle();
      expect(right.value, 4);
      await t.tap(find.text('确定').last);
      await t.pumpAndSettle();
      expect(find.text('第4 - 4节'), findsOneWidget);
      expect(model.schedule.courses, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'scrolling pins the weekday row and fades the bar and buttons together',
    (t) async {
      await Strings.load();
      final model = AppModel(
        persistent: false,
        clock: () => DateTime(2026, 12, 21, 9),
        preferences: {
          'onboarded': true,
          'language': 0,
          'haptic': false,
          'weather': false,
        },
      )..library.appearance = {'rowHeight': 145.0};
      addTearDown(model.dispose);
      await t.pumpWidget(NexioApp(model: model));
      await t.pumpAndSettle();
      final week = find.byKey(const ValueKey('home-page-1'));
      final board = find.descendant(of: week, matching: find.byType(WeekBoard));
      final row = find.descendant(
        of: board,
        matching: find.byKey(const ValueKey('weekday-row')),
      );
      final shade = find.descendant(
        of: board,
        matching: find.byType(ScheduleBarShade),
      );
      Animation<double> alpha(Finder parent) => t
          .widget<FadeTransition>(
            find.descendant(of: parent, matching: find.byType(FadeTransition)),
          )
          .opacity;
      final title = t.getRect(row);
      final clock = alpha(shade);
      final glyph = find
          .descendant(of: week, matching: find.byType(ScheduleGlyph))
          .first;
      expect(alpha(glyph), same(clock));
      expect(clock.value, 0);
      final scroller = find.descendant(
        of: board,
        matching: find.byType(SingleChildScrollView),
      );
      final controller = t.widget<SingleChildScrollView>(scroller).controller!;
      await t.dragFrom(t.getCenter(board), const Offset(0, -135));
      await t.pumpAndSettle();
      expect(controller.offset, greaterThan(10));
      expect(t.getRect(row), title);
      expect(clock.value, 1);
      expect(alpha(glyph), same(clock));
      controller.jumpTo(0);
      await t.pumpAndSettle();
      expect(clock.value, 0);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
