import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/mcp/cloud.dart';
import 'package:xzitpocket/data/transfer.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'support.dart';
import 'support_mcp.dart';

void main() {
  const config = CloudMcpConfig(
    address: 'https://cloud.example',
    token: 'test-secret',
    enabled: true,
  );
  late TestCloud server;
  late CloudMcp client;
  setUp(() {
    server = TestCloud();
    client = CloudMcp(config, network: server);
  });

  test(
    'disabled settings, unsafe endpoints and invalid tokens stay offline',
    () {
      expect(
        () => CloudMcp(const CloudMcpConfig(), network: server),
        throwsFormatException,
      );
      for (final url in [
        'http://cloud.example',
        'https://user@cloud.example',
        'https://cloud.example:44/other',
        'https://cloud.example/mcp?token=x',
        'https://cloud.example/mcp#x',
        'https://',
        'localhost',
      ]) {
        expect(
          () => CloudMcpConfig(address: url).endpoint,
          throwsFormatException,
        );
      }
      expect(
        () => CloudMcp(
          const CloudMcpConfig(
            address: 'https://cloud.example',
            token: 'bad\r\ntoken',
            enabled: true,
          ),
        ),
        throwsFormatException,
      );
      expect(server.requests, isEmpty);
      expect(config.toString(), isNot(contains(config.token)));
      expect(config.toString(), isNot(contains(config.address)));
      expect(CloudMcpConfig.read(config.record()!).endpoint, config.endpoint);
      expect(const CloudMcpConfig().record(), isNull);
    },
  );

  test('read-only probe negotiates once and sends no course data', () async {
    expect(await client.inspect(), (hasSchedule: false, revision: 0));
    expect(server.requests.map((r) => r['method']), [
      'initialize',
      'notifications/initialized',
      'tools/list',
      'tools/call',
    ]);
    expect(server.calls.single['name'], 'get_sync_status');
    expect(server.calls.single['arguments'], isEmpty);
    expect(server.sent.first['MCP-Protocol-Version'], '2025-11-25');
    for (final h in server.sent.skip(1)) {
      expect(h['MCP-Protocol-Version'], server.version);
      expect(h['Authorization'], 'Bearer test-secret');
    }
    expect(jsonEncode(server.requests), isNot(contains(config.token)));
    server = TestCloud()..structured = true;
    await CloudMcp(
      CloudMcpConfig(address: config.address, enabled: true),
      network: server,
    ).inspect();
    expect(server.sent.every((h) => !h.containsKey('Authorization')), isTrue);
  });

  for (final revision in [0, 7]) {
    test(
      'revision $revision previews exactly one timetable, confirmation is single-use',
      () async {
        final model = fixture();
        addTearDown(model.dispose);
        model.library.schedules.add(Schedule(name: '私有课表'));
        server.revision = revision;
        final upload = await client.preview(model.schedule);
        expect(upload.count, 3);
        expect(upload.before, (hasSchedule: revision > 0, revision: revision));
        expect(server.commits, 0);
        expect(
          server.calls.last['name'],
          revision == 0 ? 'import_schedule_file' : 'update_schedule_file',
        );
        final data = server.calls.last['arguments']['content'] as String;
        expect(data, FileFormat.json.encode(model.schedule));
        for (final item in ['math-front', '期中考试', '私有课表', config.token]) {
          expect(data, isNot(contains(item)));
        }
        expect(await upload.confirm(), (
          hasSchedule: true,
          revision: revision + 1,
        ));
        expect(server.calls.last['arguments'], {
          'confirm': true,
          'pending_id': 'pending-preview',
        });
        await expectLater(upload.confirm(), throwsFormatException);
        expect(server.commits, 1);
      },
    );
  }

  test(
    'server changes invalidate previews and do not expose private explanations',
    () async {
      final model = fixture();
      addTearDown(model.dispose);
      final preview = await client.preview(model.schedule);
      server.revision++;
      await expectLater(
        preview.confirm(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'safe',
            isNot(contains('private server text')),
          ),
        ),
      );
      for (final value in [
        {'requiresConfirmation': false},
        {'pendingId': 'short'},
        {'baseRevision': 4},
      ]) {
        server.overrides = value;
        await expectLater(
          client.preview(model.schedule),
          throwsFormatException,
        );
      }
      expect(server.commits, 0);
    },
  );

  test(
    'reject redirects, failed auth, unknown versions and wrong request IDs',
    () async {
      for (final code in [301, 307, 401, 403, 500]) {
        server.code = code;
        final sent = server.requests.length;
        await expectLater(client.inspect(), throwsFormatException);
        expect(server.requests, hasLength(sent + 1));
      }
      server.code = null;
      server.mismatch = true;
      await expectLater(client.inspect(), throwsFormatException);
      server.mismatch = false;
      server.version = 'other';
      await expectLater(client.inspect(), throwsFormatException);
      server.response = 'invalid private response';
      await expectLater(
        client.inspect(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'redacted',
            isNot(contains(server.response!)),
          ),
        ),
      );
    },
  );

  test('empty and oversized UTF-8 shares never initiate requests', () async {
    await expectLater(client.preview(Schedule()), throwsFormatException);
    await expectLater(
      client.preview(
        Schedule(
          courses: [
            Course(name: '测' * 700000, day: 1, weeks: [1], color: 0xff111111),
          ],
        ),
      ),
      throwsFormatException,
    );
    expect(server.requests, isEmpty);
  });
}
