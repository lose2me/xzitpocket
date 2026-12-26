import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/backups.dart';
import 'package:xzitpocket/data/dav.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/webdav_settings.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/secrets.dart';
import 'support_webdav.dart';

void main() {
  test(
    'the complete account, explicit root and last operation reopen from just the device vault',
    () async {
      final vault = BackupVault();
      final store = SecretStore(vault);
      final settings = WebDavSettings(store);
      await settings.load();
      expect(settings.fields.path, WebDavBackups.defaultPath);
      expect(settings.configured, isFalse);
      await settings.save();
      expect(vault.writes, 0);
      const root = (
        server: 'https://dav.example/',
        path: '',
        user: 'student',
        password: 'application-key',
      );
      settings.edit(root);
      await settings.save();
      final draft = WebDavSettings(store);
      await draft.load();
      expect(draft.configured, isTrue);
      expect(draft.verified, isFalse);
      expect(draft.fields, root);
      draft.setVerified(true);
      final time = DateTime(2026, 11, 12, 12, 45);
      await draft.recordOperation(time);
      await draft.save();
      expect(vault.writes, 2);
      expect(object(jsonDecode(vault.record!))['path'], '');
      final restored = WebDavSettings(store);
      await restored.load();
      expect(restored.verified, isTrue);
      expect(restored.lastOperation, time);
      restored.edit((
        server: root.server,
        user: root.user,
        password: root.password,
        path: 'new',
      ));
      expect(restored.verified, isFalse);
      expect(restored.lastOperation, isNull);
      await restored.forget();
      expect(restored.fields, WebDavSettings.defaults);
      expect(vault.record, isNull);
    },
  );

  test(
    'probe checks the exact collection, never creates it and reports denied access',
    () async {
      final net = BackupNetwork();
      final client = WebDavBackups(
        'https://dav.example/storage',
        'user',
        'secret',
        client: net,
        path: '课程/秋季',
      );
      expect(await client.connect(), isTrue);
      expect(net.requests.single.url.pathSegments, ['storage', '课程', '秋季', '']);
      expect(net.requests.single.depth, '0');
      for (final code in [401, 403, 500]) {
        net.requests.clear();
        net.answer = (_) => throw NetworkStatus(code);
        await expectLater(
          client.connect(),
          throwsA(
            isA<NetworkStatus>().having((e) => e.code, 'HTTP status', code),
          ),
        );
        expect(net.requests, hasLength(1));
        expect(net.requests.single.method, 'PROPFIND');
      }
      net.answer = (_) =>
          '<D:multistatus xmlns:D="DAV:"><D:response><D:status>HTTP/1.1 403 Forbidden</D:status></D:response></D:multistatus>';
      await expectLater(
        client.connect(),
        throwsA(isA<NetworkStatus>().having((e) => e.code, 'status', 403)),
      );
    },
  );

  test(
    'a missing custom collection requires a valid DAV parent and never accepts the login HTML',
    () async {
      final net = BackupNetwork();
      final dav = WebDavBackups(
        'https://dav.example/storage',
        'user',
        'key',
        client: net,
      );
      net.answer = (uri) {
        if (uri.path.endsWith('/backups/')) throw NetworkStatus(404);
        return '<html>login</html>';
      };
      await expectLater(dav.connect(), throwsA(isA<DavException>()));
      expect(net.requests.map((r) => r.url.path), [
        '/storage/NexioSchedule/backups/',
        '/storage/',
      ]);
      net.answer = (uri) => throw NetworkStatus(404);
      final root = WebDavBackups(
        'https://dav.example/missing',
        'user',
        'key',
        path: '',
        client: net,
      );
      await expectLater(root.connect(), throwsA(isA<NetworkStatus>()));
      expect(net.requests, hasLength(3));
    },
  );
}
