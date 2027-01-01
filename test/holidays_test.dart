import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/holiday_editor.dart';
import 'package:xzitpocket/ui/holidays.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Future<void> tap(WidgetTester t, Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) {
      if (target.evaluate().isEmpty) {
        await t.dragUntilVisible(
          target,
          find.byKey(const PageStorageKey(0)),
          const Offset(0, -152),
          maxIteration: 10,
        );
      }
      await Scrollable.ensureVisible(t.element(target), alignment: .64);
      await t.pumpAndSettle();
    }
    await t.tap(target.hitTestable());
    await t.pumpAndSettle();
  }

  Finder day(int number) => find.descendant(
    of: find.byType(NexioMonthCalendar),
    matching: find.text('$number'),
  );

  testWidgets('the empty annual page uses body weight for the import action', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const HolidaysPage());
    final action = find.textContaining('年法定节假日');
    expect(t.widget<Text>(action).style!.fontWeight, FontWeight.normal);
    await close(t);
  });

  testWidgets(
    'select a holiday across New Year, save, reopen and delete with confirmation',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const HolidaysPage());
      await tap(t, find.text('添加节假日'));
      expect(find.byType(HolidayEditor), findsOneWidget);
      await tap(t, find.byTooltip('保存'));
      expect(m.schedule.holidays, isEmpty);
      expect(find.byType(HolidayEditor), findsOneWidget);
      await t.enterText(find.byType(TextField), '跨年假');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await tap(t, day(30));
      final next = find.descendant(
        of: find.byType(NexioMonthCalendar),
        matching: find.byWidgetPredicate(
          (w) => w is NexioIcon && w.symbol == NexioSymbol.chevronForward,
        ),
      );
      await tap(t, next);
      expect(find.text('2027年1月'), findsOneWidget);
      await tap(t, day(3));
      await tap(t, find.byTooltip('保存'));
      final saved = m.schedule.holidays.single;
      expect(saved.start, DateTime(2026, 12, 30));
      expect(saved.end, DateTime(2027, 1, 3));
      expect(find.text('假'), findsOneWidget);
      await tap(t, find.text('启用节假日与调休'));
      expect(m.schedule.holidayOn(DateTime(2027, 1, 2)), isNull);
      expect(m.schedule.holidays.single, same(saved));
      await tap(t, find.text('启用节假日与调休'));
      expect(m.schedule.holidayOn(DateTime(2027, 1, 2)), same(saved));
      await tap(t, find.text('跨年假'));
      await tap(t, find.text('删除'));
      await tap(t, find.text('删除').last);
      expect(m.schedule.holidays, isEmpty);
      await close(t);
    },
  );

  testWidgets(
    'a make-up day has two independent roles and cancel discards changes',
    (t) async {
      setup(t, const Size(320, 568));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const HolidaysPage(), scale: 1.35);
      await tap(t, find.text('添加调休工作日'));
      await t.enterText(find.byType(TextField), '补班安排');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await tap(t, day(26));
      await tap(t, find.byTooltip('保存'));
      expect(find.text('请选择补课日期'), findsOneWidget);
      await tap(t, day(23));
      await tap(t, find.byTooltip('保存'));
      expect(m.schedule.holidays.single.start, DateTime(2026, 12, 26));
      expect(m.schedule.holidays.single.follow, DateTime(2026, 12, 23));
      await tap(t, find.text('补班安排'));
      await tap(t, day(28));
      await tap(t, find.byTooltip('取消'));
      expect(m.schedule.holidays.single.follow, DateTime(2026, 12, 23));
      await close(t);
    },
  );

  testWidgets(
    'split week previews a continuous pause, selects the cutoff and updates the visible rule',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const HolidaysPage());
      await tap(t, find.text('其他操作'));
      await tap(t, find.text('添加教学周重组规则'));
      expect(find.text('合并为第4周 后续顺延 +1周'), findsOneWidget);
      expect(find.text('2027/01/14–01/20'), findsOneWidget);
      await tap(t, find.text('五').first);
      expect(find.text('2027/01/16–01/22'), findsOneWidget);
      final ranges = t.widgetList<NexioRangeGrid>(find.byType(NexioRangeGrid));
      expect(ranges.first.selection, {1, 2, 3, 4, 5});
      expect(ranges.last.selection, {6, 7});
      await tap(t, find.text('下半段周次'));
      expect(find.text('2027/01/18–2027/01/24'), findsOneWidget);
      final picker = t.widget<NexioNumberPicker>(
        find.byType(NexioNumberPicker),
      );
      picker.controller.jumpToValue(6);
      await t.pumpAndSettle();
      expect(find.text('2027/01/25–2027/01/31'), findsOneWidget);
      await tap(t, find.text('确定'));
      expect(find.text('2027/01/16–01/29'), findsOneWidget);
      expect(m.schedule.rules, isEmpty);
      await tap(t, find.byTooltip('保存'));
      expect(m.schedule.rules.single.cut, 5);
      expect(m.schedule.rules.single.second, 6);
      expect(m.schedule.dateOf(4, 6), DateTime(2027, 1, 30));
      expect(find.text('重组规则 1'), findsOneWidget);
      await tap(t, find.text('重组规则 1'));
      await tap(t, find.text('删除'));
      await tap(t, find.text('删除').last);
      expect(m.schedule.rules, isEmpty);
      await close(t);
    },
  );

  for (final (size, lang, scale) in [
    (const Size(320, 524), 4, 1.5),
    (const Size(728, 345), 3, 1.3),
    (const Size(1180, 820), 1, 1.0),
  ]) {
    testWidgets(
      'holiday editor and reorganization keep actions reachable $size',
      (t) async {
        setup(t, size);
        final m = fixture(language: lang);
        addTearDown(m.dispose);
        String tr(String text) => Strings.translate(lang, text);
        await show(t, m, const HolidaysPage(), scale: scale);
        await tap(t, find.text(tr('添加节假日')));
        expect(find.byType(NexioMonthCalendar), findsOneWidget);
        await tap(t, find.byTooltip(tr('取消')));
        await tap(t, find.text(tr('其他操作')));
        await tap(t, find.text(tr('添加教学周重组规则')));
        await Scrollable.ensureVisible(
          t.element(find.text(tr('课程暂停'))),
          alignment: .5,
        );
        await t.pumpAndSettle();
        expect(find.text(tr('课程暂停')).hitTestable(), findsOneWidget);
        await tap(t, find.byTooltip(tr('取消')));
        expect(m.schedule.rules, isEmpty);
        await close(t);
      },
    );
  }
}
