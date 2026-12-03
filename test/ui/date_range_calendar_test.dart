import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/ui/date_range_calendar_sheet.dart';

void main() {
  testWidgets('date tabs edit both boundaries and return an ordered range', (
    tester,
  ) async {
    final first = DateTime(2025, 5, 1);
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
                      initial: (DateTime(2025, 5, 4), DateTime(2025, 5, 8)),
                      minDate: first,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('选择日期'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('10').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('2025/5/10 – 2025/5/10'), findsOneWidget);
    await tester.tap(find.text('结束日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12').hitTestable());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('确定'));
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result, (DateTime(2025, 5, 10), DateTime(2025, 5, 12)));
  });
}
