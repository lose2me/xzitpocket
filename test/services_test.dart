import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/values.dart';
import 'support_service.dart';
import 'model_test.dart' show MemoryStore;

void main() {
  final today = DateTime.utc(2026, 12, 25);
  DateTime now() => today;
  late ServiceDouble service;
  late NexioSession session;
  setUp(() {
    service = ServiceDouble();
    session = service.open();
  });
  tearDown(() => session.close());
  test(
    'missing or stale policy never touches the platform or network',
    () async {
      for (final v in [null, 0, 3, 4]) {
        service.prefs['consentVersion'] = v;
        await session.start(now);
        await expectLater(session.profile(), throwsFormatException);
        await expectLater(session.request('notice'), throwsFormatException);
      }
      expect(service.device.reads, 0);
      expect(service.requests, isEmpty);
      expect(service.saves, 0);
    },
  );
  test(
    'the installation is recorded once only after a successful reply',
    () async {
      final waits = <int>[];
      int installs = 0;
      service.reply = (r) {
        if (r.body['event_type'] == 'install' && ++installs < 3) {
          throw NetworkStatus(503);
        }
        return {};
      };
      await Future.wait([
        for (var i = 0; i < 3; i++)
          session.start(now, wait: (d) async => waits.add(d.inSeconds)),
      ]);
      expect(service.device.reads, 1);
      expect(waits, [1, 2]);
      expect(service.requests.length, 4);
      final active = service.requests.first;
      expect(active.url.path, '/api/stats/report');
      expect(active.method, 'POST');
      expect(active.body, {
        'device_id': 'app-specific',
        'event_type': 'active',
        'timestamp': today.millisecondsSinceEpoch,
        'android_version': '17',
        'device_model': 'model',
        'brand': 'example',
        'manufacturer': 'OEM',
        'app_version': '3.0.0',
        'sdk_level': 37,
        'platform': 'android',
      });
      expect(service.prefs['installReported'], true);
      expect(service.saves, 1);
      session.close();
      session = service.open();
      await session.start(now);
      expect(service.requests.length, 5);
      expect(service.requests.last.body['event_type'], 'active');
    },
  );
  test(
    'offline startup has bounded retries and can try again next launch',
    () async {
      service.reply = (_) => throw const SocketException('offline');
      await session.start(now, wait: (_) async {});
      expect(service.requests.length, 6);
      expect(service.saves, 0);
      expect(service.prefs.containsKey('installReported'), isFalse);
      session.close();
      session = service.open();
      service.reply = (_) => {};
      await session.start(now);
      expect(service.requests.length, 8);
      expect(service.prefs['installReported'], true);
    },
  );
  test(
    'revoking during profile lookup or backoff cannot send later events',
    () async {
      service.device.pending = Completer<void>();
      final pending = session.start(now);
      session.close();
      service.device.pending!.complete();
      await pending;
      expect(service.requests, isEmpty);
      session = service.open();
      service.reply = (_) => throw NetworkStatus(429);
      await session.start(now, wait: (_) async => session.close());
      expect(service.requests.length, 2);
      expect(service.saves, 0);
    },
  );
  test(
    'stale in-flight replies cannot mark a new consent as reported',
    () async {
      final done = Completer<void>();
      final started = Completer<void>();
      service.reply = (r) async {
        if (r.body['event_type'] == 'install') started.complete();
        await done.future;
        return {};
      };
      final result = session.start(now);
      await started.future;
      session.close();
      done.complete();
      await result;
      expect(service.saves, 0);
      expect(service.prefs.containsKey('installReported'), isFalse);
    },
  );
  test(
    'Harmony uses a random app-local identifier and reuses it after restart',
    () async {
      service.device.info
        ..['platform'] = 'harmony'
        ..remove('device_id');
      final id = (await session.profile()).str('device_id');
      expect(id.length, 36);
      session.close();
      session = service.open();
      expect((await session.profile()).str('device_id'), id);
    },
  );
  test(
    'a failed device identifier does not create unattributed reports',
    () async {
      service.device.info['device_id'] = '';
      await session.start(now);
      expect(service.requests, isEmpty);
      expect(service.saves, 0);
    },
  );
  test(
    'cancelled network groups reject new requests before opening a socket',
    () async {
      final n = Network(scope: NetworkScope()..close());
      await expectLater(
        n.request(api('stats/report')),
        throwsA(isA<HttpException>()),
      );
      await expectLater(
        n.bytes(Uri.parse('http://example.invalid')),
        throwsFormatException,
      );
      await expectLater(
        n.bytes(Uri.parse('https://user:password@example.invalid')),
        throwsFormatException,
      );
    },
  );
  test(
    'upgrades, rollback and revocation all require explicit consent, retaining schedules',
    () async {
      final store = MemoryStore();
      final model = AppModel(device: store);
      addTearDown(model.dispose);
      model.schedule.name = 'physics';
      model.put('onboarded', true);
      await model.saved;
      final old = await AppModel.open(device: store);
      addTearDown(old.dispose);
      expect(old.onboarded, isFalse);
      old.agree();
      await old.saved;
      final opened = await AppModel.open(device: store);
      addTearDown(opened.dispose);
      expect(opened.onboarded, isTrue);
      final s = opened.session;
      await opened.revoke();
      expect(s.active, isFalse);
      expect(opened.onboarded, isFalse);
      expect(
        object(jsonDecode(store.latest!)['prefs'])['consentVersion'],
        isNull,
      );
      store.latest = 'broken';
      final restored = await AppModel.open(device: store);
      addTearDown(restored.dispose);
      expect(restored.recovered, isTrue);
      expect(restored.schedule.name, 'physics');
      expect(restored.onboarded, isFalse);
      expect(restored.session.active, isFalse);
    },
  );
}
