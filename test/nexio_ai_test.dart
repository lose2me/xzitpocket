import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/ai_providers.dart';
import 'package:xzitpocket/data/nexio_ai.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/platform/ai_envelope.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/platform/secrets.dart';
import 'package:xzitpocket/ui/ai.dart';
import 'package:xzitpocket/ui/ai/shorten.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';
import 'support_service.dart';

/// Verify the HTTP boundary independently of platform crypto. Actual encryption
/// and corrupt-tag rejection are exercised by the native integration suite.
class _Transport extends Device {
  final requests = <Json>[];
  final keys = <Uint8List>[];
  Json reply = {};
  int opens = 0;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    final fields = object(args);
    final key = fields['key'] as Uint8List;
    if (method == 'sealAi') {
      expectSync(key, hasLength(32));
      expectSync(fields['iv'], hasLength(12));
      expectSync(fields['publicKey'], hasLength(294));
      requests.add(
        jsonDecode(utf8.decode(fields['data'] as Uint8List)) as Json,
      );
      keys.add(key);
      return [Uint8List(256), Uint8List(17)] as T;
    }
    expectSync(method, 'openAi');
    expectSync(key, same(keys.last));
    opens++;
    return utf8.encode(jsonEncode(reply)) as T;
  }
}

const capabilities = {
  'enabled': true,
  'model': 'id',
  'model_display': 'Model X',
  'tasks': ['shrink_classrooms'],
  'quota': {
    'shrink': {'used': 2, 'limit': 5},
  },
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  late ServiceDouble server;
  late NexioSession session;
  late NexioAi ai;
  late _Transport envelope;
  setUp(() {
    envelope = _Transport()..reply = capabilities;
    server = ServiceDouble()
      ..reply = (r) {
        expectSync(r.method, 'POST');
        expectSync(r.body.keys, unorderedEquals(['ek', 'iv', 'ct']));
        return {
          'iv': base64Encode(Uint8List(12)),
          'ct': base64Encode(Uint8List(20)),
        };
      };
    session = server.open();
    ai = NexioAi(session, AiEnvelope(envelope));
  });
  tearDown(() => session.close());

  test(
    'only reviewed course and classroom strings are sent inside the envelope',
    () async {
      final status = await ai.capabilities();
      expect(status.enabled, isTrue);
      expect(status.model, 'Model X');
      expect(status.quota, (used: 2, limit: 5));
      expect(envelope.requests.single, {'device_id': 'app-specific'});
      expect(server.requests.single.url, api('ai/capabilities'));
      envelope.reply = {
        'ok': true,
        'remaining': 2,
        'result': {
          'lines': ['线性代数与解析几何=线代', '第二教学楼A303=二教A303', '别的课程=别', '第三教学楼=<>'],
        },
      };
      final result = await ai.shorten({
        '线性代数与解析几何': 2,
        '第二教学楼A303': 1,
        '第三教学楼': 1,
      });
      expect(envelope.requests.last, {
        'device_id': 'app-specific',
        'task': 'shrink_classrooms',
        'args': {
          'courses': ['线性代数与解析几何'],
          'classrooms': ['第二教学楼A303', '第三教学楼'],
        },
      });
      expect(result.remaining, 2);
      expect(result.aliases, {'线性代数与解析几何': '线代', '第二教学楼A303': '二教A303'});
      expect(server.requests.last.url, api('ai/task'));
      expect(envelope.keys[0], isNot(same(envelope.keys[1])));
      expect(envelope.keys, everyElement(everyElement(0)));
      envelope.reply = {
        'ok': true,
        'result': {'lines': []},
      };
      expect((await ai.shorten({'课程': 2})).aliases, isEmpty);
      envelope.reply = {'ok': true};
      await expectLater(ai.shorten({'课程': 2}), throwsFormatException);
    },
  );

  test(
    'plaintext, reflected ciphertext and revoked consent never reach the decoder',
    () async {
      server.reply = (_) => {'error': 'private text'};
      await expectLater(
        ai.capabilities(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            isNot(contains('private')),
          ),
        ),
      );
      server.reply = (r) => r.body;
      await expectLater(ai.capabilities(), throwsFormatException);
      server.reply = (_) {
        session.close();
        return {};
      };
      await expectLater(ai.capabilities(), throwsFormatException);
      await expectLater(ai.capabilities(), throwsFormatException);
      expect(envelope.opens, 0);
      expect(server.requests, hasLength(3));
      expect(envelope.keys, everyElement(everyElement(0)));
    },
  );

  test(
    'keys are bound to provider destinations; malformed labels fail before profile lookup',
    () async {
      expect(AiProvider.presets.length, 14);
      final stale = AiSettings.read({
        'provider': 'glm',
        'url': 'https://old.example',
        'key': 'old',
      });
      expect(stale.key, isEmpty);
      expect(
        AiSettings.read({'provider': 'old', 'key': 'old'}).record(),
        isNull,
      );
      for (final labels in [
        <String, int>{},
        {'x=y': 1},
        {'a\nb': 2},
        {'x＝y': 1},
      ]) {
        await expectLater(ai.shorten(labels), throwsFormatException);
      }
      expect(server.device.reads, 0);
    },
  );

  testWidgets(
    'retries only read capabilities, display alias and limit on small large-type screens',
    (t) async {
      setup(t, const Size(320, 607));
      final m = fixture();
      addTearDown(m.dispose);
      final normal = server.reply;
      server.reply = (_) => throw const SocketException('offline');
      await show(t, m, AiPage(free: ai), scale: 1.4);
      await t.pumpAndSettle();
      expect(find.text('暂时拿不到额度信息'), findsOneWidget);
      server.reply = normal;
      await t.ensureVisible(find.text('重试'));
      await t.tap(find.text('重试'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 800));
      expect(find.text('剩余 3 次'), findsOneWidget);
      expect(find.text('今天已用 2 / 5 次'), findsOneWidget);
      expect(find.text('当前使用 Nexio 免费额度，模型：Model X'), findsOneWidget);
      await t.ensureVisible(find.text('测试'));
      await t.pump();
      await t.tap(find.text('测试'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('Nexio 免费 AI 可用'), findsOneWidget);
      expect(
        server.requests.map((r) => r.url),
        everyElement(api('ai/capabilities')),
      );
      expect(server.requests, hasLength(3));
      await close(t);
    },
  );

  testWidgets(
    'an aborted preview spends no local edits, free AI sends no teacher or exam',
    (t) async {
      setup(t, const Size(465, 840));
      final m = fixture();
      addTearDown(m.dispose);
      envelope.reply = {
        'ok': true,
        'remaining': 1,
        'result': {
          'lines': ['多元微积分与线性代数基础=微积分'],
        },
      };
      await show(t, m, Scaffold(body: ShortenLabels(free: ai)));
      await t.tap(find.text('一键精简'));
      await t.pumpAndSettle();
      expect(server.requests, isEmpty);
      await t.tap(find.text('教学楼 A 101'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('发送 ('));
      await t.pumpAndSettle();
      final sent = object(envelope.requests.single['args']);
      expect(sent['classrooms'], isEmpty);
      expect(sent['courses'], ['多元微积分与线性代数基础', '同节课', '早读']);
      expect(find.text('预览简称'), findsWidgets);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(m.reminderSettings, isEmpty);
      await close(t);
    },
  );

  test('a failed write does not poison later writes', () async {
    final store = SecretStore(_FirstWriteFails());
    await expectLater(
      store.write('test', {'first': 1}),
      throwsA(isA<PlatformException>()),
    );
    await store.write('test', {'last': 2});
    expect(await store.read('test'), {'last': 2});
  });
}

class _FirstWriteFails extends Device {
  int attempt = 0;
  String? data;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method == 'readSecret') return data as T?;
    if (attempt++ == 0) throw PlatformException(code: 'locked');
    data = object(args).str('value');
    return null;
  }
}
