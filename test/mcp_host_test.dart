import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/mcp/host.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/domain/values.dart';
import 'support_vault.dart';

class _DelayedRead extends VaultDevice {
  final unlock = Completer<void>();
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method == 'readSecret') await unlock.future;
    return super.call(method, args);
  }
}

void main() {
  late AppModel app;
  late VaultDevice device;
  late McpHost host;

  setUp(() {
    device = VaultDevice();
    app = AppModel(
      device: device,
      persistent: false,
      preferences: {
        'onboarded': true,
        'consentVersion': NexioSession.policyVersion,
      },
    );
    host = McpHost(app, port: 0);
  });
  tearDown(() async {
    await host.close();
    app.dispose();
  });

  test(
    'an explicit opt-in persists a protected token across restarts',
    () async {
      await host.restore();
      expect(host.server, isNull);
      await host.enable(const LocalAccess());
      final token = host.server!.token;
      expect(token.length, greaterThan(20));
      expect((await host.read()).token, token);
      expect(jsonEncode(app.prefs), isNot(contains(token)));
      expect(app.prefs['mcpEnabled'], isTrue);
      final old = host.server!.session;
      await host.close();
      await expectLater(
        old.invoke('get_semester_info', {}),
        throwsFormatException,
      );
      await host.restore();
      expect(host.server!.token, token);
      expect(
        host.server!.session.available.every((tool) => !tool.write),
        isTrue,
      );
      await host.disable();
      await host.restore();
      expect(host.server, isNull);
    },
  );

  test(
    'opening another screen retains queries but cannot approve writes',
    () async {
      await host.enable(const LocalAccess(token: 'chosen', write: true));
      final service = host.server!;
      expect(service.token, 'chosen');
      expect(
        (await service.session.invoke('get_semester_info', {}))['schedule'],
        app.schedule.name,
      );
      final newCourse = {
        'name': 'Test',
        'day_of_week': 1,
        'start_section': 1,
        'end_section': 2,
      };
      Future<Json> change() async {
        final preview = await service.session.invoke('add_course', newCourse);
        return service.session.invoke('add_course', {
          'pending_id': preview['pending_id'],
          'confirm': true,
        });
      }

      await expectLater(change(), throwsFormatException);
      expect(app.schedule.courses, isEmpty);
      host.approve = (_) async => true;
      await change();
      expect(app.schedule.courses.single.name, 'Test');
      host.approve = null;
      await expectLater(change(), throwsFormatException);
      expect(app.schedule.courses, hasLength(1));
    },
  );

  test(
    'an occupied port cancels automatic startup and never switches ports',
    () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(socket.close);
      host = McpHost(app, port: socket.port);
      await host.save(const LocalAccess(token: 'test'));
      app.prefs['mcpEnabled'] = true;
      await host.restore();
      expect(host.server, isNull);
      expect(app.prefs.flag('mcpEnabled'), isFalse);
    },
  );

  test(
    'withdrawing consent cancels a delayed restore before binding',
    () async {
      final delayed = _DelayedRead();
      final m = AppModel(
        device: delayed,
        persistent: false,
        preferences: {
          'onboarded': true,
          'consentVersion': NexioSession.policyVersion,
          'mcpEnabled': true,
        },
      );
      addTearDown(m.dispose);
      await m.mcp.save(const LocalAccess(token: 'secret'));
      final loading = m.mcp.restore();
      await m.revoke();
      delayed.unlock.complete();
      await loading;
      expect(m.mcp.server, isNull);
      expect(m.prefs.flag('mcpEnabled'), isFalse);
    },
  );

  test(
    'a malformed secret cannot leave a socket or enable auto-start',
    () async {
      await expectLater(
        host.enable(const LocalAccess(token: 'bad\r\nvalue')),
        throwsFormatException,
      );
      expect(app.prefs.flag('mcpEnabled'), isFalse);
      expect(host.server, isNull);
    },
  );
}
