import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/app_page.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/utils/snackbar_helper.dart';

void main() {
  testWidgets('only the top-right action refreshes a scrollable page', (
    tester,
  ) async {
    var refreshes = 0;
    final pending = Completer<void>();
    await tester.pumpWidget(
      AppView(
        home: AppPage(
          title: '查询',
          onRefresh: () {
            refreshes++;
            return pending.future;
          },
          child: const AppPageListView(
            showScrollbar: false,
            children: [SizedBox(height: 1200)],
          ),
        ),
      ),
    );

    final page = tester.getRect(find.byType(AppPage));
    final title = tester.getCenter(find.text('查询'));
    final action = find.byType(AppRefreshAction);
    expect(title.dx, page.center.dx);
    expect(tester.getCenter(action).dx, greaterThan(title.dx));
    expect(tester.getCenter(action).dy, title.dy);

    await tester.drag(find.byType(ListView), const Offset(0, 450));
    await tester.pumpAndSettle();
    expect(refreshes, 0);

    await tester.tap(action);
    await tester.pump();
    expect(refreshes, 1);
    expect(find.byType(MiuixCircularProgressIndicator), findsOneWidget);

    await tester.tapAt(tester.getCenter(action));
    await tester.pump();
    expect(refreshes, 1);

    pending.complete();
    await tester.pump();
    expect(find.byType(MiuixCircularProgressIndicator), findsNothing);
    dismissAppSnackBar();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
