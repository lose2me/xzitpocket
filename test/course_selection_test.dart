import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Finder grid(String name) => find.byKey(ValueKey('course-$name'));
  Finder choice(String name, String value) =>
      find.descendant(of: grid(name), matching: find.text(value));
  Set<int> selected(WidgetTester t, String name) =>
      t.widget<NexioRangeGrid>(grid(name)).selection;
  Future<void> selectRange(
    WidgetTester t,
    String name,
    String start,
    String end,
  ) async {
    final finger = await t.startGesture(t.getCenter(choice(name, start)));
    await t.pump(const Duration(milliseconds: 600));
    await finger.moveTo(t.getCenter(choice(name, end)));
    await t.pump();
    await finger.up();
    await t.pumpAndSettle();
  }

  testWidgets(
    'create multiple weekdays in a single save using long holds across a row break (#17)',
    (t) async {
      setup(t, const Size(370, 1000));
      final model = fixture()..schedule.courses.clear();
      addTearDown(model.dispose);
      await show(
        t,
        model,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => editEntry(context, Slot(monday.date)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, '音乐课');
      await t.pumpAndSettle();
      await selectRange(t, 'days', '三', '五');
      expect(selected(t, 'days'), {1, 3, 4, 5});
      await selectRange(t, 'weeks', '5', '8');
      await selectRange(t, 'weeks', '12', '14');
      expect(selected(t, 'weeks'), {5, 6, 7, 8, 12, 13, 14});
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      expect(model.schedule.courses.map((c) => c.day), [1, 3, 4, 5]);
      expect(model.schedule.courses.map((c) => c.id).toSet(), hasLength(4));
      for (final c in model.schedule.courses) {
        expect(c.name, '音乐课');
        expect(c.weeks, {5, 6, 7, 8, 12, 13, 14});
      }
      await close(t);
    },
  );

  testWidgets(
    'editing stays single-day and requires choosing weeks again only when moving days',
    (t) async {
      setup(t, const Size(360, 900));
      final m = fixture();
      addTearDown(m.dispose);
      final c = Course(name: '绘画', day: 1, weeks: [2, 3], first: 2, last: 3);
      await show(
        t,
        m,
        Scaffold(
          body: EntryEditor(slot: Slot(monday.date), course: c),
        ),
      );
      await t.tap(choice('days', '一'));
      await t.pumpAndSettle();
      expect(selected(t, 'days'), {1});
      expect(selected(t, 'weeks'), {2, 3});
      await t.tap(choice('days', '三'));
      await t.pumpAndSettle();
      expect(selected(t, 'days'), {3});
      expect(selected(t, 'weeks'), isEmpty);
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      expect(find.text('请选择上课周次'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets('a make-up day selects the replaced weekday and teaching week', (
    t,
  ) async {
    setup(t, const Size(390, 920));
    final m = fixture();
    addTearDown(m.dispose);
    final date = monday.addDays(5);
    m.schedule.holidays.add(
      Holiday(date, date, '补课', follow: monday.addDays(9)),
    );
    await show(
      t,
      m,
      Scaffold(
        body: EntryEditor(
          slot: Slot(date, lesson: m.schedule.lessonsOn(date).first),
        ),
      ),
    );
    expect(selected(t, 'days'), {3});
    expect(selected(t, 'weeks'), {2});
    await close(t);
  });
}
