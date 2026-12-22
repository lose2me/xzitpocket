import 'package:dio/dio.dart';
// The vendored Talker screen uses Flutter's original Material widgets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';
import 'package:xzitpocket/services/talker.dart' as app;

void main() {
  test(
    'local history excludes login credentials and keeps the failed port',
    () async {
      final dio = Dio();
      addTearDown(() => dio.close(force: true));
      addTearDown(app.talker.cleanHistory);
      dio.interceptors.add(app.talkerDioLogger);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.uri.port == 8070) {
              handler.reject(
                DioException.connectionError(
                  requestOptions: options,
                  reason: 'PRIVATE',
                ),
                true,
              );
              return;
            }
            handler.resolve(
              Response<String>(
                requestOptions: options,
                statusCode: 201,
                data: 'TGT-PRIVATE',
                headers: Headers.fromMap({
                  'set-cookie': ['PRIVATE'],
                }),
              ),
              true,
            );
          },
        ),
      );
      await dio.post<String>(
        'https://ca.xzit.edu.cn/cas/v1/tickets',
        data: {'username': 'PRIVATE', 'password': 'PRIVATE'},
        options: Options(headers: {'cookie': 'PRIVATE'}),
      );
      await dio.post<String>(
        'https://ca.xzit.edu.cn/cas/v1/tickets/TGT-PRIVATE',
      );
      await expectLater(
        dio.get('http://pgzlbz.xzit.edu.cn:8070/loginSSO?code=PRIVATE'),
        throwsA(isA<DioException>()),
      );
      final output = app.talker.history.text();
      expect(output, contains('Status: 201'));
      expect(output, contains('pgzlbz.xzit.edu.cn:8070'));
      expect(output, isNot(contains('PRIVATE')));
    },
  );

  testWidgets('keeps log records visible after the app bar settles', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
      ..debug('visible debug record');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            // ignore: deprecated_member_use
            MaterialUiCompatibilityBridge(child: child!),
        home: TalkerScreen(talker: talker, isLogsExpanded: false),
      ),
    );
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    final record = find.text('visible debug record');
    expect(record, findsOneWidget);
    expect(tester.getTopLeft(record).dy, lessThan(844));
    expect(
      tester
          .widget<legacy.SliverAppBar>(find.byType(legacy.SliverAppBar))
          .expandedHeight,
      lessThan(300),
    );

    await tester.tap(find.byIcon(legacy.Icons.settings_rounded));
    await tester.pumpAndSettle();
    expect(find.text('日志设置'), findsOneWidget);
    expect(find.text('启用'), findsNothing);
    expect(find.textContaining('上报'), findsNothing);
    legacy.Navigator.of(tester.element(find.text('日志设置'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(legacy.Icons.menu_rounded));
    await tester.pumpAndSettle();
    expect(find.text('清空历史'), findsOneWidget);
    expect(find.text('分享日志文件'), findsOneWidget);
  });
}
