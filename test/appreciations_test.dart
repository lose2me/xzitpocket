import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/appreciations.dart';
import 'package:xzitpocket/ui/about/support.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';
import 'support_service.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  late ServiceDouble api;
  late AppreciationClient client;
  setUp(() {
    api = ServiceDouble();
    client = AppreciationClient(api.open());
  });
  tearDown(() => client.session.close());

  Json supporter(String name) => {
    'nickname': name,
    'amount': '¥10.00',
    'time': '2026-12-22',
    'remark': '  保持更新  ',
  };

  test(
    'public lists use separate offsets without reading a device id',
    () async {
      api.reply = (_) => {
        'records': [
          for (final n in ['[匿名]', '  [Jane] ', 'Other', 'Fourth'])
            supporter(n),
        ],
        'has_more': true,
      };
      expect(await client.top(), hasLength(3));
      final page = await client.recent(10);
      expect(page.more, isTrue);
      expect(page.items.first.nickname, '匿名');
      expect(page.items[1].nickname, 'Jane');
      expect(page.items[1].remark, '保持更新');
      expect(api.requests.first.url.path, '/api/appreciations/top');
      expect(api.requests.first.url.queryParameters, {'limit': '3'});
      expect(api.requests.last.url.path, '/api/appreciations');
      expect(api.requests.last.url.queryParameters, {
        'offset': '10',
        'limit': '10',
      });
      expect(
        api.requests.every((r) => r.method == 'GET' && r.body.isEmpty),
        isTrue,
      );
      expect(api.device.reads, 0);
      client.session.close();
      await expectLater(client.top(), throwsFormatException);
      expect(api.requests, hasLength(2));
    },
  );

  testWidgets(
    'a failed page can retry in place without losing the podium or earlier rows',
    (t) async {
      setup(t, const Size(1024, 1200));
      final m = fixture();
      addTearDown(m.dispose);
      var retry = false;
      api.reply = (req) {
        if (req.url.path.endsWith('top')) {
          return {
            'records': [supporter('Alice')],
          };
        }
        final offset = req.url.queryParameters['offset'];
        if (offset == '0') {
          return {
            'records': [supporter('[匿名]')],
            'has_more': true,
          };
        }
        if (!retry) throw const FormatException('offline');
        return {
          'records': [supporter('Bob')],
        };
      };
      await show(t, m, SupportPage(client: client));
      await t.pumpAndSettle();
      expect(find.text('捐赠支持'), findsWidgets);
      expect(find.text('支持原作者 HaoZai000'), findsOneWidget);
      final update = t.widget<Text>(find.text('持续更新'));
      expect(update.textAlign, TextAlign.end);
      expect(find.text('虚位以待'), findsNWidgets(2));
      expect(find.text('匿名'), findsOneWidget);
      expect(find.text('名单暂时没拉下来'), findsOneWidget);
      retry = true;
      await t.tap(find.text('重试'));
      await t.pumpAndSettle();
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(
        api.requests.where((r) => r.url.queryParameters['offset'] == '1'),
        hasLength(2),
      );
      expect(api.device.reads, 0);
      await close(t);
    },
  );

  testWidgets(
    'narrow text, emoji and rotation preserve results when the top list is late',
    (t) async {
      setup(t, const Size(294, 520));
      final m = fixture(language: 4, dark: true);
      addTearDown(m.dispose);
      final top = Completer<Json>();
      api.reply = (r) => r.url.path.endsWith('top')
          ? top.future
          : {
              'records': [supporter('🧑🏽‍💻 Example')],
            };
      await show(t, m, SupportPage(client: client), scale: 1.85);
      await t.pumpAndSettle();
      final position = t
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      position.jumpTo(position.maxScrollExtent);
      await t.pumpAndSettle();
      expect(find.text('🧑🏽‍💻 Example'), findsOneWidget);
      expect(find.text('🧑🏽‍💻'), findsOneWidget);
      top.complete({
        'records': [supporter('A' * 65), supporter('🇨🇳M'), supporter('Test')],
      });
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(1194, 834);
      await t.pumpAndSettle();
      expect(api.requests, hasLength(2));
      expect(t.takeException(), isNull);
      await close(t);
    },
  );
}
