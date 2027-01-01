import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/card_origins.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/ui/timeline_axis.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  Future<void> dismiss(WidgetTester t) async {
    await t.tapAt(const Offset(15, 40));
    await t.pumpAndSettle();
  }

  Finder card(String title) => find.byWidgetPredicate(
    (w) => w is ScheduleCard && w.block.first.title == title,
  );

  testWidgets('a single tablet week never opens a course behind its dates', (
    t,
  ) async {
    setup(t, const Size(1180, 640));
    final m = fixture()..prefs['tabletSplit'] = false;
    addTearDown(m.dispose);
    await show(t, m, const Home());
    final grid = find
        .descendant(of: weekPages, matching: find.byType(SingleChildScrollView))
        .first;
    final scroll = t.widget<SingleChildScrollView>(grid).controller!;
    final early = card('早读');
    expect(early.hitTestable(), findsOneWidget);
    final y = t.getCenter(weekdayRow).dy;
    scroll.jumpTo(scroll.offset + t.getCenter(early).dy - y);
    await t.pumpAndSettle();
    expect(t.getCenter(early).dy, closeTo(y, .1));
    expect(early.hitTestable(), findsNothing);
    for (final point in [
      t.getCenter(early),
      Offset(t.getTopLeft(early).dx + 6, y),
    ]) {
      expect(t.getRect(early).contains(point), isTrue);
      await t.tapAt(point);
      await t.pumpAndSettle();
      expect(find.byType(NexioMorphTransition), findsNothing);
      expect(weekdayRow, findsOneWidget);
    }
    await close(t);
  });

  testWidgets(
    'tapping an exact overlap after editing resolves current entries (#124, #125)',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      await show(t, m, const Home());
      final name = m.schedule.courses.first.name;
      await t.tap(card(name));
      await t.pumpAndSettle();
      expect(find.text('2门重叠课程'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.byTooltip('更多').last);
      await t.pumpAndSettle();
      expect(find.text('编辑'), findsNWidgets(2));
      expect(find.byType(TextField), findsNWidgets(2));
      await dismiss(t);
      final old = m.schedule.courses[1];
      m.upsert(
        Course(
          id: old.id,
          name: '新课',
          day: old.day,
          weeks: old.weeks,
          custom: old.custom,
          room: '一教',
        ),
      );
      await t.pumpAndSettle();
      await t.tap(card(name));
      await t.pumpAndSettle();
      expect(find.text('新课'), findsWidgets);
      expect(find.text('同节课'), findsNothing);
      await dismiss(t);
      m.upsert(old.copy(custom: const Span(620, 670)));
      await t.pumpAndSettle();
      await t.tap(card(name));
      await t.pumpAndSettle();
      expect(find.text('编辑'), findsOneWidget);
      await dismiss(t);
      await close(t);
      m.dispose();
    },
  );
  testWidgets(
    'an interrupted expansion restores its grid origin before the next tap',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture()..schedule.courses.removeAt(1);
      addTearDown(m.dispose);
      await show(t, m, const Home());
      final source = card(m.schedule.courses.first.name);
      final rect = t.getRect(source);
      await t.tap(source);
      await t.pump();
      await t.pump(const Duration(milliseconds: 40));
      final fade = find.descendant(
        of: find.descendant(of: source, matching: find.byType(CardOrigin)),
        matching: find.byType(FadeTransition),
      );
      expect(
        t.widget<FadeTransition>(fade.first).opacity.value,
        inExclusiveRange(0, 1),
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.getRect(source), rect);
      expect(source.hitTestable(), findsOneWidget);
      await t.tap(source);
      await t.pumpAndSettle();
      expect(find.text('编辑'), findsOneWidget);
      expect(t.widget<FadeTransition>(fade.first).opacity.value, 0);
      await dismiss(t);
      expect(t.getRect(source), rect);
      await close(t);
    },
  );
  testWidgets(
    'per-week and term note edits survive switching scope in one sheet',
    (t) async {
      setup(t, const Size(320, 590));
      final m = fixture()..schedule.courses.removeAt(1);
      await show(t, m, const Home());
      await t.tap(card(m.schedule.courses.first.name));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '仅今天');
      await t.pump();
      await t.tap(find.text('仅第1周'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '学期备注');
      await t.pump();
      await t.tap(find.text('所有周'));
      await t.pumpAndSettle();
      expect(find.text('仅今天'), findsOneWidget);
      await dismiss(t);
      expect(m.schedule.courses.first.noteAt(1), '仅今天');
      expect(m.schedule.courses.first.noteAt(2), '学期备注');
      await close(t);
      m.dispose();
    },
  );
  testWidgets(
    'long hold across frames opens the toolbar and edits the selected course',
    (t) async {
      setup(t, const Size(390, 800));
      final m = fixture();
      await show(t, m, const Home());
      final held = await t.startGesture(t.getCenter(card('早读')));
      await t.pump(const Duration(milliseconds: 140));
      await t.pump(const Duration(milliseconds: 450));
      await held.up();
      await t.pumpAndSettle();
      expect(find.byTooltip('编辑'), findsOneWidget);
      await t.tap(find.byTooltip('编辑'));
      await t.pumpAndSettle();
      expect(find.text('编辑课程'), findsOneWidget);
      expect(find.text('早读'), findsWidgets);
      await close(t);
      m.dispose();
    },
  );
  testWidgets(
    'timeline switch centres now, keeps the morning lesson visible, then resets the grid even with an in-place style change',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      await show(t, m, const Home());
      final name = m.schedule.courses.first.name;
      expect(card(name).hitTestable(), findsOneWidget);
      expect(t.getTopLeft(card(name)).dy, lessThan(250));
      m.style['timeline'] = true;
      m.changed();
      await t.pumpAndSettle();
      expect(card(name).hitTestable(), findsOneWidget);
      final viewport = t.getRect(find.byType(WeekBoard));
      final middle = viewport.center.dy;
      expect(t.getTopLeft(card(name)).dy, closeTo(middle - 72 + 2, 1));
      m.style['timeline'] = false;
      m.changed();
      await t.pumpAndSettle();
      expect(card(name).hitTestable(), findsOneWidget);
      expect(t.getTopLeft(card(name)).dy, lessThan(250));
      await close(t);
      m.dispose();
    },
  );
  testWidgets(
    'adding from a two-section course retains both lessons and starts with empty fields',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture()..schedule.courses.removeAt(1);
      addTearDown(m.dispose);
      m.schedule.courses[0] = m.schedule.courses.first.copy(
        last: 2,
        note: 'Do not copy',
      );
      await show(t, m, const Home());
      await t.tap(card(m.schedule.courses.first.name));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('添加').last);
      await t.pumpAndSettle();
      final editor = t.widget<EntryEditor>(find.byType(EntryEditor));
      expect(editor.slot.lesson?.index, 1);
      expect(editor.slot.last, 2);
      expect(editor.slot.date, monday.date);
      expect(editor.course, isNull);
      expect(
        find.descendant(
          of: find.byType(EntryEditor),
          matching: find.text('Do not copy'),
        ),
        findsNothing,
      );
      await close(t);
    },
  );

  testWidgets('an early class leaves the last lesson visible in portrait', (
    t,
  ) async {
    const portrait = Size(834, 1210);
    setup(t, portrait);
    final m = fixture();
    addTearDown(m.dispose);
    m.schedule.courses = [
      Course(name: '早课', day: 2, weeks: [1], custom: const Span(275, 385)),
      Course(id: 'late', name: '晚自习', day: 1, first: 12, last: 12, weeks: [1]),
    ];
    await show(t, m, const Home());
    final late = find.byKey(const ValueKey('drag-late-2026-12-21'));
    for (final size in [portrait, const Size(1210, 834), portrait]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      if (size == portrait) {
        expect(t.getBottomLeft(late).dy, lessThanOrEqualTo(size.height - 8));
        expect(late.hitTestable(), findsOneWidget);
      }
    }
    await close(t);
  });

  testWidgets(
    'resizing a tablet keeps the same fraction of the lesson under the dates',
    (t) async {
      const portrait = Size(834, 1210);
      setup(t, portrait);
      final m = fixture();
      addTearDown(m.dispose);
      m.schedule.courses = [
        Course(name: '早课', day: 2, weeks: [1], custom: const Span(425, 470)),
        Course(id: 'slot', name: '高数', day: 1, first: 1, last: 1, weeks: [1]),
      ];
      await show(t, m, const Home());
      final grid = find.descendant(
        of: find.byType(WeekBoard),
        matching: find.byType(SingleChildScrollView),
      );
      final card = find.byKey(const ValueKey('drag-slot-2026-12-21'));
      double row() => t.getSize(card).height + 4;
      double top() =>
          t.getTopLeft(card).dy - 2 - t.getBottomLeft(weekdayRow).dy;
      final initial = row();
      final scroll = t.widget<SingleChildScrollView>(grid).controller!;
      final anchor = top() + initial * .35;
      expect(anchor, lessThanOrEqualTo(scroll.position.maxScrollExtent));
      scroll.jumpTo(anchor);
      await t.pumpAndSettle();
      expect(-top() / row(), closeTo(.35, .01));
      t.view.physicalSize = const Size(1210, 834);
      await t.pumpAndSettle();
      expect(row(), lessThan(initial));
      expect(-top() / row(), closeTo(.35, .01));
      t.view.physicalSize = portrait;
      await t.pumpAndSettle();
      expect(-top() / row(), closeTo(.35, .01));
      await close(t);
    },
  );

  testWidgets(
    'the weekly timeline centers the same time after rotating before and after a drag',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture()..style['timeline'] = true;
      addTearDown(m.dispose);
      await show(t, m, const Home());
      double offset() =>
          t.getCenter(find.byType(TimelineNow)).dy -
          t.getCenter(find.byType(WeekBoard)).dy;
      expect(offset(), closeTo(0, 1));
      Future<void> resize(Size size) async {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
      }

      await resize(const Size(770, 360));
      expect(offset(), closeTo(0, 1));
      await resize(const Size(360, 780));
      expect(offset(), closeTo(0, 1));
      await t.timedDragFrom(
        const Offset(260, 575),
        const Offset(0, -65),
        const Duration(seconds: 1),
      );
      await t.pumpAndSettle();
      final afterDrag = offset();
      expect(afterDrag, lessThan(-30));
      await resize(const Size(740, 440));
      expect(offset(), closeTo(afterDrag, 1));
      await resize(const Size(360, 780));
      expect(offset(), closeTo(afterDrag, 1));
      await close(t);
    },
  );

  testWidgets(
    'day timeline pinch scales the ruler independently of the week view',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture()..style['dayTimeline'] = true;
      await show(t, m, const Home());
      await t.tap(find.text('今日').last);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('day-timeline')), findsOneWidget);
      final a = await t.startGesture(const Offset(100, 440));
      final b = await t.startGesture(const Offset(230, 530));
      await t.pump();
      await a.moveBy(const Offset(0, -45));
      await b.moveBy(const Offset(0, 45));
      await t.pump();
      await b.up();
      await a.up();
      await t.pumpAndSettle();
      expect(m.style.real('dayHourHeight'), greaterThan(72));
      expect(m.style.flag('timeline'), false);
      await close(t);
      m.dispose();
    },
  );
  testWidgets('a landscape keyboard leaves the course editor usable', (
    t,
  ) async {
    setup(t, const Size(680, 320));
    final m = fixture();
    await show(
      t,
      m,
      Material(
        child: SizedBox.expand(
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: 106,
              child: EntryEditor(slot: Slot(monday.date)),
            ),
          ),
        ),
      ),
      scale: 1.4,
      keyboard: 214,
    );
    expect(find.byTooltip('保存').hitTestable(), findsOneWidget);
    await close(t);
    m.dispose();
  });
}
