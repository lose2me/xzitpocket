import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:xzitpocket/ui/date_range_calendar_sheet.dart';

import 'tool_test_app.dart';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final previousMonth = DateTime(now.year, now.month - 1);
  final previousDay = DateTime(now.year, now.month - 1, 22);

  testWidgets('scrollable months accept both endpoints in either order', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.reset);
    final (open, readResult) = await _mount(tester, previousMonth);
    await open();

    final monthList = tester.widget<ListView>(find.byType(ListView));
    expect(monthList.reverse, isFalse);
    final earlier = find.text('${previousDay.day}').first;
    final latest = find.text('${today.day}').last;
    expect(
      tester.getTopLeft(earlier).dy,
      lessThan(tester.getTopLeft(latest).dy),
    );
    await tester.tap(latest);
    await tester.pumpAndSettle();
    await tester.tap(earlier);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(readResult(), (
      DateTime.utc(previousDay.year, previousDay.month, previousDay.day),
      DateTime.utc(today.year, today.month, today.day),
    ));
  });

  testWidgets('select all spans the full history on a short viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 410);
    addTearDown(tester.view.reset);
    final (open, readResult) = await _mount(tester, previousMonth);
    await open();

    await tester.tap(find.text('选择全部'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(readResult(), (
      DateTime.utc(previousMonth.year, previousMonth.month),
      DateTime.utc(today.year, today.month, today.day),
    ));
  });
}

Future<(Future<void> Function(), (DateTime, DateTime)? Function())> _mount(
  WidgetTester tester,
  DateTime minimum,
) async {
  (DateTime, DateTime)? result;
  await tester.pumpWidget(
    toolTestApp(
      home: Builder(
        builder: (context) => Center(
          child: FButton(
            child: const Text('选择日期'),
            onPress: () async {
              result = await Navigator.of(context).push<(DateTime, DateTime)>(
                PageRouteBuilder(
                  pageBuilder: (_, _, _) => AppDateRangeCalendarPage(
                    initial: (minimum, minimum),
                    minDate: minimum,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  return (
    () async {
      await tester.tap(find.text('选择日期'));
      await tester.pumpAndSettle();
    },
    () => result,
  );
}
