import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/kit.dart';

Future<void> selectProvider(WidgetTester t, String label) async {
  await t.ensureVisible(find.text('服务商'));
  await t.tap(find.text('服务商'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text(label).last);
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

Future<Finder> openCustomModel(WidgetTester t) async {
  await t.tap(find.text('AI 功能'));
  await t.pumpAndSettle();
  await selectProvider(t, '自定义');
  final field = find.descendant(
    of: find.byWidgetPredicate((w) => w is EntryField && w.label == '模型名'),
    matching: find.byType(TextField),
  );
  await t.ensureVisible(field);
  await t.pumpAndSettle();
  return field;
}
