import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/ui/date_range_calendar_sheet.dart';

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
    expect(monthList.reverse, isTrue);
    final earlier = _day(previousDay);
    final latest = _day(today);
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

    expect(readResult(), (previousDay, today));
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

    expect(readResult(), (previousMonth, today));
  });
}

Finder _day(DateTime date) =>
    find.bySemanticsLabel('${date.year}年${date.month}月${date.day}日');

Future<(Future<void> Function(), (DateTime, DateTime)? Function())> _mount(
  WidgetTester tester,
  DateTime minimum,
) async {
  (DateTime, DateTime)? result;
  await tester.pumpWidget(
    AppView(
      home: Builder(
        builder: (context) => Center(
          child: MiuixTextButton(
            '选择日期',
            onPressed: () async {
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
