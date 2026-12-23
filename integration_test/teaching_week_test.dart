import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/ui/holidays.dart';
import 'package:xzitpocket/ui/kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a held weekday range rolls back on cancel and only commits on save',
    (t) async {
      await Strings.load();
      final start = DateTime(2026, 12, 21);
      final model = AppModel(
        persistent: false,
        clock: () => start,
        preferences: {'language': 0, 'haptic': false},
      );
      addTearDown(model.dispose);
      model.schedule.start = start;
      await t.pumpWidget(
        ModelScope(
          model: model,
          child: Strings(
            index: 0,
            child: MaterialApp(
              theme: nexioTheme(brightness: Brightness.light),
              home: const HolidaysPage(),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final title in ['其他操作', '添加教学周重组规则']) {
        await t.tap(find.text(title));
        await t.pumpAndSettle();
      }
      final ranges = find.byType(NexioRangeGrid);
      Finder weekday(String day) =>
          find.descendant(of: ranges.first, matching: find.text(day));
      void expectCut(int day) {
        final rows = t.widgetList<NexioRangeGrid>(ranges);
        expect(rows.first.selection, {for (int i = 1; i <= day; i++) i});
        expect(rows.last.selection, {for (int i = day + 1; i <= 7; i++) i});
        expect(model.schedule.rules, isEmpty);
      }

      expectCut(3);
      await t.ensureVisible(weekday('三'));
      await t.pumpAndSettle();
      for (final cancel in [true, false]) {
        final gesture = await t.startGesture(t.getCenter(weekday('三')));
        await t.pump(const Duration(milliseconds: 600));
        await gesture.moveTo(t.getCenter(weekday('五')));
        await t.pumpAndSettle();
        expectCut(5);
        if (cancel) {
          await gesture.cancel();
        } else {
          await gesture.up();
        }
        await t.pumpAndSettle();
        expectCut(cancel ? 3 : 5);
      }
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      expect(model.schedule.rules.single.cut, 5);
      expect(model.schedule.dateOf(4, 6), DateTime(2027, 1, 23));
      expect(model.schedule.isPause(DateTime(2027, 1, 16)), isTrue);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
