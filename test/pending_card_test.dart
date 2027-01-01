import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/day_timeline.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/pending_card.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final day = monday.date;
  const lessons = [
    Lesson(1, 0, 1, Span(480, 525), ''),
    Lesson(2, 0, 2, Span(535, 585), ''),
    Lesson(3, 1, 1, Span(790, 820), ''),
  ];
  final time = GridAxis(lessons, [], timeline: true, hour: 60);

  test(
    'a tap is centred using the local section duration and clamped to a quarter hour',
    () {
      for (final (minute, start, end) in [
        (0, 0, 45),
        (480, 465, 510),
        (502, 480, 525),
        (525, 510, 555),
        (526, 495, 545),
        (560, 540, 590),
        (600, 585, 615),
        (1439, 1410, 1440),
      ]) {
        final slot = time.hit(day, minute.toDouble())!;
        expect(
          (slot.span!.start, slot.span!.end),
          (start, end),
          reason: 'minute=$minute',
        );
      }
      expect(time.hit(day, -1), isNull);
      expect(time.hit(day, 1440), isNull);
      expect(time.dropTime(day, 525, 45)?.span?.start, 525);
      expect(time.dropTime(day, 1439, 50)?.span?.start, 1390);
      expect(time.dropTime(day, -2, 45)?.span?.start, 0);
      expect(time.dropTime(day, -3, 45), isNull);
    },
  );

  test(
    'stretch crosses the anchor without accumulating rounding or including the wrong break',
    () {
      final original = time.hit(day, 502)!;
      expect(time.stretch(original, -72).range.toString(), '06:50-08:45');
      expect(time.stretch(original, 72).range.toString(), '08:00-09:55');
      expect(time.stretch(original, -1500).range.toString(), '00:00-08:45');
      expect(time.stretch(original, 1500).range!.end, 1440);
      expect(time.stretch(original, 2), original);
      final grid = GridAxis(lessons, []);
      final second = grid.hit(day, grid.tops[1] + 2)!;
      expect(grid.stretch(second, -54).range.toString(), '08:00-09:45');
      expect(grid.stretch(second, 39).range.toString(), '08:55-09:45');
      expect(grid.stretch(second, 40).range.toString(), '08:55-13:40');
      expect(grid.stretch(second, 1000).last, 3);
    },
  );

  final plus = find.byKey(const ValueKey('pending-slot'));
  // The weekday hit area ends 2 dp above the first lesson.
  double gridTop(WidgetTester t) => t.getBottomLeft(weekdayRow).dy + 2;

  Future<void> start(WidgetTester t, AppModel model) async {
    setup(t, const Size(390, 844));
    addTearDown(model.dispose);
    model.schedule.courses.clear();
    model.library.agenda.clear();
    await show(t, model, const Home());
    await t.pumpAndSettle();
  }

  testWidgets(
    'grid plus moves between columns, resizes by sections and opens the editor on release',
    (t) async {
      final m = fixture();
      await start(t, m);
      final top = gridTop(t);
      await t.tapAt(Offset(58, top + 27));
      await t.pumpAndSettle();
      expect(t.getTopLeft(plus).dy, top);
      final left = t.getCenter(plus).dx;
      await t.tapAt(Offset(261, top + 81));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      final middle = t.getCenter(plus).dx;
      await t.pumpAndSettle();
      expect(middle, inExclusiveRange(left, t.getCenter(plus).dx));
      final press = await t.startGesture(t.getCenter(plus));
      await press.moveBy(const Offset(0, 108));
      await t.pumpAndSettle();
      expect(t.getSize(plus).height, closeTo(162, .1));
      expect(find.byType(EntryEditor), findsNothing);
      await press.up();
      await t.pumpAndSettle();
      final slot = t.widget<EntryEditor>(find.byType(EntryEditor)).slot;
      expect(slot.lesson!.index, 2);
      expect(slot.last, 4);
      expect(slot.range!.start, 535);
      expect(find.text('第2 - 4节'), findsOneWidget);
      await close(t);
    },
  );

  for (final today in [false, true]) {
    testWidgets(
      'timeline stretch forwards the newest snapped time to the course form (today=$today)',
      (t) async {
        final m = fixture()..prefs['tab'] = today ? 0 : 1;
        m.style[today ? 'dayTimeline' : 'timeline'] = true;
        await start(t, m);
        final target = today
            ? find.byType(DayTimeline)
            : find.byType(WeekBoard);
        final board = t.getRect(target);
        await t.tapAt(Offset(190, board.top + board.height * .68));
        await t.pumpAndSettle();
        expect(plus, findsOneWidget);
        final initial = t
            .widget<PendingCard>(
              find.ancestor(of: plus, matching: find.byType(PendingCard)),
            )
            .slot!;
        expect(initial.span!.duration, 45);
        expect(initial.span!.start % 15, 0);
        final finger = await t.startGesture(t.getCenter(plus));
        await finger.moveBy(const Offset(0, 36));
        await t.pump(const Duration(milliseconds: 40));
        await finger.moveBy(const Offset(0, -72));
        await finger.up();
        await t.pumpAndSettle();
        final editor = t.widget<EntryEditor>(find.byType(EntryEditor));
        expect(editor.kind, EntryKind.course);
        expect(editor.slot.span!.duration, 75);
        expect(editor.slot.span!.end, initial.span!.end);
        expect(editor.slot.date, initial.date);
        await close(t);
      },
    );
  }

  testWidgets(
    'a cancelled stretch keeps the selected range without opening the editor',
    (t) async {
      final m = fixture();
      await start(t, m);
      final top = gridTop(t);
      await t.tapAt(Offset(110, top + 27));
      await t.pumpAndSettle();
      expect(t.getTopLeft(plus).dy, top);
      final finger = await t.startGesture(t.getCenter(plus));
      await finger.moveBy(const Offset(0, 60));
      await finger.cancel();
      await t.pumpAndSettle();
      expect(find.byType(EntryEditor), findsNothing);
      await t.tap(plus);
      await t.pumpAndSettle();
      expect(find.byType(EntryEditor), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'horizontal week paging retains the scrolled hour and switching modes clears the old selection',
    (t) async {
      final m = fixture()..style['timeline'] = true;
      await start(t, m);
      Finder ruler() => find.descendant(
        of: find.byType(WeekBoard),
        matching: find.text('12:00'),
      );
      double noon() => t.getTopLeft(ruler()).dy;
      final original = noon();
      await t.dragFrom(const Offset(28, 542), const Offset(0, -165));
      await t.pumpAndSettle();
      final moved = noon();
      expect(moved, lessThan(original - 100));
      await t.drag(weekPages, const Offset(-295, 0));
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      expect(noon(), closeTo(moved, 1));
      await t.tapAt(const Offset(178, 371));
      await t.pumpAndSettle();
      expect(plus, findsOneWidget);
      m.style['timeline'] = false;
      m.changed();
      await t.pumpAndSettle();
      expect(plus, findsNothing);
      final first = find.descendant(
        of: find.byType(WeekBoard),
        matching: find.text('08:00'),
      );
      expect(first, findsOneWidget);
      expect(
        t.getCenter(first).dy - t.getBottomLeft(weekdayRow).dy,
        inInclusiveRange(0, 54),
      );
      await close(t);
    },
  );

  testWidgets(
    'in-place style edits resize the active day ruler while a finished pinch keeps its position',
    (t) async {
      final m = fixture()..prefs['tab'] = 0;
      m.style['dayTimeline'] = true;
      await start(t, m);
      double hour() =>
          t.getTopLeft(find.text('12:00')).dy -
          t.getTopLeft(find.text('11:00')).dy;
      expect(hour(), closeTo(72, .01));
      m.style['dayHourHeight'] = 109.0;
      m.changed(sync: false);
      await t.pumpAndSettle();
      expect(hour(), closeTo(109, .01));
      final one = await t.startGesture(const Offset(190, 464));
      final two = await t.startGesture(const Offset(190, 594));
      await t.pump();
      await two.moveBy(const Offset(0, 38));
      await t.pump();
      final target = t.getTopLeft(find.text('10:00')).dy;
      await one.up();
      await two.up();
      await t.pumpAndSettle();
      expect(hour(), greaterThan(109));
      expect(t.getTopLeft(find.text('10:00')).dy, closeTo(target, .5));
      await close(t);
    },
  );
}
