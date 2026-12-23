import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  DateTime? result;
  Future<NexioDateController> open(
    WidgetTester t, {
    bool annual = false,
    int language = 0,
    Size size = const Size(360, 780),
    double scale = 1,
  }) async {
    result = null;
    setup(t, size);
    final model = fixture(language: language);
    addTearDown(model.dispose);
    await show(
      t,
      model,
      Scaffold(
        body: Builder(
          builder: (c) => NexioButton(
            'open',
            onPressed: () async {
              result = await pickDate(
                c,
                DateTime(2028, 1, 31),
                help: '开始上课日期',
                annual: annual,
              );
            },
          ),
        ),
      ),
      scale: scale,
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final picker = t.widget<NexioDatePicker>(find.byType(NexioDatePicker));
    expect(picker.showYear, !annual);
    expect(find.byType(NexioNumberPicker), findsNWidgets(annual ? 2 : 3));
    return picker.controller;
  }

  Future<void> finish(WidgetTester t, String label) async {
    final button = find.text(label);
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    await close(t);
  }

  testWidgets('month ends and leap day stay valid across a year change', (
    t,
  ) async {
    final date = await open(t);
    expect(find.text('开始上课日期'), findsOneWidget);
    date.month.jumpToValue(2);
    await t.pumpAndSettle();
    expect(date.value, DateTime(2028, 2, 29));
    date.year.jumpToValue(2031);
    await t.pumpAndSettle();
    expect(find.text('28日'), findsOneWidget);
    await finish(t, '确定');
    expect(result, DateTime(2031, 2, 28));
  });

  testWidgets(
    'annual rules use a leap reference year and Japanese date units',
    (t) async {
      final date = await open(t, annual: true, language: 3);
      date.month.jumpToValue(2);
      await t.pumpAndSettle();
      expect(find.text('2月'), findsOneWidget);
      expect(find.text('29日'), findsOneWidget);
      await finish(t, 'OK');
      expect(result, DateTime(2000, 2, 29));
    },
  );

  testWidgets('short viewport, large text and cancellation', (t) async {
    final date = await open(
      t,
      language: 4,
      size: const Size(284, 274),
      scale: 2,
    );
    final picker = t.widget<NexioDatePicker>(find.byType(NexioDatePicker));
    expect(NexioDateField.values.map(picker.label!), ['Year', 'Month', 'Day']);
    expect(find.text('Jan'), findsOneWidget);
    date.year.jumpToValue(2190);
    await t.pumpAndSettle();
    await finish(t, 'Cancel');
    expect(result, isNull);
  });

  testWidgets('accept while the year is still moving reads the centred date', (
    t,
  ) async {
    final date = await open(t);
    await t.fling(
      find.byType(ListWheelScrollView).first,
      const Offset(0, -130),
      850,
    );
    await t.pump(const Duration(milliseconds: 30));
    expect(date.year.position.isScrollingNotifier.value, isTrue);
    final visible = date.value;
    expect(visible.year, greaterThan(2028));
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(result, visible);
    await close(t);
  });
}
