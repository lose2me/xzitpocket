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
import 'package:xzitpocket/ui/app_controls.dart';
import 'package:xzitpocket/ui/app_page.dart';

import 'package:xzitpocket/ui/date_range_calendar_sheet.dart';
import 'package:xzitpocket/utils/snackbar_helper.dart';

import 'tool_test_app.dart';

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
      toolTestApp(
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

  testWidgets('the services tile uses the latest ledger balance', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'student_id': '25000000'});
    final prefs = PreferencesStorage();
    await prefs.init();
    final manager = ToolsDataManager.instance;
    manager.clear();
    addTearDown(manager.clear);
    manager.ykt = const YktDetailResult(
      balance: YktBalanceResult(balance: '1.00', cardNo: 'test'),
      transactions: [
        YktTransaction(
          time: '2026-11-19 09:15:00',
          location: '食堂',
          amount: '-1',
          balance: '23.00',
          type: '消费',
        ),
        YktTransaction(
          time: '2026-11-20 09:15:00',
          location: '食堂',
          amount: '-2',
          balance: '21.00',
          type: '消费',
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferencesStorageProvider.overrideWithValue(prefs)],
        child: toolTestApp(home: const ToolsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('21.00 元'), findsOneWidget);
    expect(find.text('1.00 元'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('paging and history preserve the live card summary', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesStorage();
    await prefs.init();
    const result = YktDetailResult(
      balance: YktBalanceResult(balance: '1.00', cardNo: 'test'),
      transactions: [
        YktTransaction(
          time: '2026-11-20 09:15:00',
          location: '今日消费',
          amount: '-8.00',
          balance: '21.00',
          type: '消费',
        ),
      ],
      nextPage: 2,
    );
    await prefs.setYktCache(jsonEncode(result.toJson()));
    final service = _HistoryService();
    await tester.pumpWidget(
      toolTestApp(
        home: CampusCardPage(
          result: result,
          studentId: '25000000',
          password: '',
          preferencesStorage: prefs,
          service: service,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('21.00 元'), findsOneWidget);
    expect(find.text('未圈存金额 0.00 元'), findsOneWidget);
    final more = find.text('加载更多交易');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(service.pages, [2]);
    expect(find.text('今日消费'), findsOneWidget);
    expect(find.text('历史转账'), findsOneWidget);
    expect(more, findsNothing);

    final field = find.byType(AppTextField);
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    final date = DateTime(2026, 10, 15);
    Navigator.of(tester.element(find.byType(AppDateRangeCalendarPage)))
        .pop((date, date));
    await tester.pumpAndSettle();
    expect(service.pages, [2, 1]);
    expect(service.range, ('2026-10-15', '2026-10-15'));
    expect(find.text('今日消费'), findsNothing);
    expect(find.text('历史转账'), findsOneWidget);
    expect(find.text('21.00 元'), findsOneWidget);
    expect(find.text('未圈存金额 0.00 元'), findsOneWidget);
    expect(find.text('余 21.00'), findsNothing);
    expect(prefs.getYktCache(), jsonEncode(result.toJson()));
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
          child: toolTestApp(home: const ToolsPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('一卡通查询'));
      await tester.pumpAndSettle();

      expect(find.byType(CampusCardPage), findsOneWidget);
      expect(find.text('请连接网络后重试'), findsOneWidget);
      expect(checks, 1);

      await tester.drag(
        find.byType(AppRefreshIndicator).last,
        const Offset(0, 350),
      );
      await tester.pumpAndSettle();
      expect(checks, 2);
      dismissAppSnackBar();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _HistoryService extends YktService {
  final pages = <int>[];
  (String, String)? range;
  @override
  Future<YktTransactionPage> getTransactions(
    String username,
    String password, {
    required String start,
    required String end,
    required int page,
  }) async {
    pages.add(page);
    range = (start, end);
    return (
      items: const [
        YktTransaction(
          time: '2026-10-15 10:00:00',
          location: '历史转账',
          amount: '20',
          balance: '21.00',
          type: '转账',
          terminal: '转帐前置机',
        ),
      ],
      nextPage: null,
    );
  }
}
