import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/ai.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/ui/ai.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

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
  testWidgets(
    'AI provider is opt-in and only accepted aliases update reminders',
    (t) async {
      setup(t, const Size(560, 1000));
      final backend = FakeChat()..reply = '多元微积分与线性代数基础=多元微积分';
      final m = fixture();
      await show(t, m, AiPage(network: backend));
      expect(backend.requests, isEmpty);
      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), url);
      await t.enterText(fields.at(1), 'custom-model');
      await t.enterText(fields.at(2), key);
      await t.tap(find.text('通知精简缩略语'));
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
