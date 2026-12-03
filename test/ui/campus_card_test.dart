import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xzitpocket/pages/tools/campus_card_page.dart';
import 'package:xzitpocket/pages/tools/tools_page.dart';
import 'package:xzitpocket/providers/config_provider.dart';
import 'package:xzitpocket/services/preferences_storage.dart';
import 'package:xzitpocket/services/tools_data_manager.dart';
import 'package:xzitpocket/services/ykt_service.dart';
import 'package:xzitpocket/ui/app_page.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/utils/snackbar_helper.dart';

void main() {
  testWidgets('renders fewer transactions than one page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesStorage();
    await preferences.init();
    const result = YktDetailResult(
      balance: YktBalanceResult(balance: '21.00', cardNo: 'test'),
      transactions: [
        YktTransaction(
          time: '2026-12-01 12:00:00',
          location: '第一食堂',
          amount: '-8.00',
          balance: '21.00',
          type: '消费',
        ),
      ],
    );
    await preferences.setYktCache(jsonEncode(result.toJson()));

    await tester.pumpWidget(
      AppView(
        home: CampusCardPage(
          result: result,
          studentId: '26000000',
          password: '',
          preferencesStorage: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('第一食堂'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'opens the detail page offline without cached data and can retry',
    (tester) async {
      SharedPreferences.setMockInitialValues({'student_id': '26000000'});
      final prefs = PreferencesStorage();
      await prefs.init();
      final manager = ToolsDataManager.instance;
      manager.clear();
      addTearDown(manager.clear);
      final messenger = tester.binding.defaultBinaryMessenger;
      const secureStorage = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      const connectivity = MethodChannel(
        'dev.fluttercommunity.plus/connectivity',
      );
      var checks = 0;
      messenger.setMockMethodCallHandler(secureStorage, (_) async => 'test');
      messenger.setMockMethodCallHandler(connectivity, (_) async {
        checks++;
        return ['none'];
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(secureStorage, null);
        messenger.setMockMethodCallHandler(connectivity, null);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [preferencesStorageProvider.overrideWithValue(prefs)],
          child: const AppView(home: ToolsPage()),
        ),
      );
    await tester.pumpAndSettle();
      await tester.tap(find.text('一卡通查询'));
      await tester.pumpAndSettle();

      expect(find.byType(CampusCardPage), findsOneWidget);
      expect(find.text('请连接网络后重试'), findsOneWidget);
      expect(checks, 1);

      await tester.tap(find.byType(AppRefreshAction));
      await tester.pumpAndSettle();
      expect(checks, 2);
      dismissAppSnackBar();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
