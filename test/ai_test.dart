import 'dart:convert';
import 'package:xzitpocket/data/ai_providers.dart';
import 'package:xzitpocket/ui/ai/shorten.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/platform/secrets.dart';
import 'package:xzitpocket/ui/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/ai.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/ui/ai.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

class VaultDevice extends Device {
  final data = <String, String>{};
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method == 'readSecret') return data[args] as T?;
    expectSync(method, 'writeSecret');
    final item = object(args);
    if (item['value'] == null) {
      data.remove(item.str('name'));
    } else {
      data[item.str('name')] = item.str('value');
    }
    return null;
  }
}

Future<void> selectProvider(WidgetTester t, String label) async {
  await t.ensureVisible(find.text('服务商'));
  await t.tap(find.text('服务商'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text(label).last);
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

class FakeChat extends Network {
  String reply = '无需精简';
  String? malformed;
  final requests = <Json>[];
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expect(url.toString(), 'https://model.example/v1/chat/completions');
    expect(method, 'POST');
    expect(headers['Authorization'], 'Bearer demo-key');
    expect(body, isNot(contains('demo-key')));
    requests.add(object(jsonDecode(body!)));
    return malformed ??
        jsonEncode({
          'choices': [
            {
              'message': {'content': reply},
            },
          ],
        });
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  const url = 'https://model.example/v1/';
  const key = 'demo-key';
  test(
    'only selected names leave the client and unknown replacements are rejected',
    () async {
      final backend = FakeChat()..reply = '计算机体系结构=计组\n未选择=新\nA123=A123';
      final client = AiClient(url, 'test', key, network: backend);
      expect(await client.shorten({'计算机体系结构', 'A123'}), {'计算机体系结构': '计组'});
      final message = objects(backend.requests.single['messages']).last;
      expect(jsonDecode(message.str('content')), ['计算机体系结构', 'A123']);
      backend.reply = '无法匹配=无';
      await expectLater(client.shorten({'计算机体系结构'}), throwsFormatException);
      backend.reply = '无需精简';
      expect(await client.shorten({'A123'}), isEmpty);
      expect(ShortLabel({'scope': 1, 'aliases': ' =A'}).room('A123'), 'A123');
    },
  );
  test(
    'the provider URL and key are validated before any network operation',
    () {
      for (final address in [
        'http://model.example',
        'https://user@model.example',
        'https://model.example?a=b',
        'https://model.example/#id',
        'localhost',
      ]) {
        expect(() => AiClient(address, 'test', key), throwsFormatException);
      }
      expect(() => AiClient(url, 'test', 'one\r\ntwo'), throwsFormatException);
      expect(() => AiClient(url, '', key), throwsFormatException);
      expect(
        AiClient('${url}chat/completions', 'test', key).endpoint.path,
        '/v1/chat/completions',
      );
    },
  );
  test('invalid provider messages never echo responses or API keys', () async {
    final backend = FakeChat()..malformed = 'not JSON demo-key';
    await expectLater(
      AiClient(url, 'test', key, network: backend).test(),
      throwsA(
        isA<FormatException>().having(
          (e) => e.toString(),
          'safe error',
          isNot(contains(key)),
        ),
      ),
    );
  });
  testWidgets('changing the URL or provider never reuses a saved key', (
    t,
  ) async {
    setup(t, const Size(392, 844));
    final vault = VaultDevice();
    final store = SecretStore(vault);
    final m = fixture();
    addTearDown(m.dispose);
    final backend = FakeChat()..reply = 'OK';
    await store.write(
      AiSettings.storageKey,
      const AiSettings(
        provider: AiProvider.custom,
        url: url,
        model: 'test',
        key: key,
      ).record(),
    );
    await show(t, m, AiPage(network: backend, store: store));
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(t.widget<TextField>(fields.last).obscureText, isTrue);
    expect(t.widget<TextField>(fields.last).controller!.text, key);
    await t.ensureVisible(find.text('测试'));
    await t.tap(find.text('测试'));
    await t.pumpAndSettle();
    expect(backend.requests, isEmpty);
    expect(find.textContaining('model.example'), findsWidgets);
    await t.tap(find.text('测试').last);
    await t.pumpAndSettle();
    expect(backend.requests, hasLength(1));
    expect(find.textContaining('连接正常'), findsOneWidget);
    await t.enterText(fields.first, 'https://other.example/v1');
    await t.pumpAndSettle();
    expect(t.widget<TextField>(fields.last).controller!.text, isEmpty);
    expect(find.textContaining('连接正常'), findsNothing);
    await t.enterText(fields.last, 'new-key');
    await selectProvider(t, 'DeepSeek');
    expect(find.text('deepseek-flash'), findsOneWidget);
    expect(t.widget<TextField>(fields.last).controller!.text, isEmpty);
    expect(
      AiSettings.read(await store.read(AiSettings.storageKey)).key,
      isEmpty,
    );
    await selectProvider(t, '每日免费 AI');
    expect(vault.data, isEmpty);
    expect(find.byType(TextField), findsNothing);
    expect(backend.requests, hasLength(1));
    await close(t);
  });

  testWidgets(
    'AI provider is opt-in and only accepted aliases update reminders',
    (t) async {
      setup(t, const Size(560, 1000));
      final backend = FakeChat()..reply = '多元微积分与线性代数基础=多元微积分';
      final m = fixture();
      final store = SecretStore(VaultDevice());
      await show(t, m, AiPage(network: backend, store: store));
      expect(find.text('每日免费 AI'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await selectProvider(t, '自定义');
      expect(backend.requests, isEmpty);
      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), url);
      await t.enterText(fields.at(1), 'custom-model');
      await t.enterText(fields.at(2), key);
      await t.ensureVisible(find.text('通知精简缩略语'));
      await t.tap(find.text('通知精简缩略语'));
      await t.pumpAndSettle();
      expect(find.byType(RemindersPage), findsOneWidget);
      expect(find.text('通知外观').hitTestable(), findsOneWidget);
      expect(jsonEncode(m.prefs), isNot(contains(key)));
      final saved = AiSettings.read(await store.read(AiSettings.storageKey));
      expect(saved.key, key);
      await close(t);
      await show(
        t,
        m,
        Scaffold(
          body: ShortenLabels(network: backend, store: store),
        ),
      );
      await t.tap(find.text('一键精简'));
      await t.pumpAndSettle();
      expect(backend.requests, isEmpty);
      await t.tap(find.text('教学楼 A 101'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('发送 ('));
      await t.pumpAndSettle();
      expect(backend.requests.length, 1);
      final body = jsonEncode(backend.requests.single);
      expect(body, isNot(contains('教学楼 A 101')));
      expect(body, isNot(contains('Teacher Example')));
      expect(body, isNot(contains('期中考试')));
      expect(m.prefs['reminders'], isNull);
      await t.tap(find.textContaining('应用 ('));
      await t.pumpAndSettle();
      expect(jsonEncode(m.prefs), isNot(contains(key)));
      final original = m.schedule.courses.first.name;
      expect(original, '多元微积分与线性代数基础');
      expect(
        ShortLabel(object(m.prefs['reminders'])).course(original),
        '多元微积分',
      );
      await close(t);
      m.dispose();
    },
  );
}
