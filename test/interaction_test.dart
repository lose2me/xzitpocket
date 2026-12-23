import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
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
      expect(find.byIcon(Icons.edit_square), findsOneWidget);
      await t.tap(find.byIcon(Icons.edit_square));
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
      final middle = (t.getBottomLeft(weekdayRow).dy + viewport.bottom) / 2;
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
