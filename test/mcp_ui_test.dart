import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/mcp/cloud.dart';
import 'package:xzitpocket/platform/secrets.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/mcp.dart';
import 'package:xzitpocket/ui/mcp/cloud.dart';

import 'support.dart';
import 'support_mcp.dart';
import 'support_vault.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  late AppModel model;
  late TestCloud network;
  late SecretStore store;
  late VaultDevice vault;
  setUp(() {
    model = fixture();
    network = TestCloud();
    vault = VaultDevice();
  });
  tearDown(() => model.dispose());

  testWidgets('local address matches Android and copied feedback resets', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    String? value;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') value = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await show(t, model, const McpPage());
    expect(find.text('本地 MCP'), findsOneWidget);
    expect(find.text('云端 MCP'), findsOneWidget);
    expect(model.mcp.server, isNull);
    await t.tap(find.text('复制'));
    await t.pump();
    expect(value, 'http://127.0.0.1:26611/mcp');
    expect(find.text('已复制'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1600));
    expect(find.text('复制'), findsOneWidget);
    await close(t);
  });

  Future<void> open(WidgetTester t, {double scale = 1}) async {
    store = SecretStore(vault);
    await show(
      t,
      model,
      PageShell(
        'MCP 服务',
        children: [
          CloudMcpSection(store: store, network: network),
          const SizedBox(height: 1800),
        ],
      ),
      scale: scale,
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final target = find.text(label);
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> configure(WidgetTester t) async {
    await tap(t, '启用云端连接');
    await t.enterText(find.byType(TextField).first, 'https://cloud.example');
    await t.enterText(find.byType(TextField).last, 'test-value');
    await t.pump(const Duration(milliseconds: 600));
    expect(network.requests, isEmpty);
  }

  testWidgets(
    'disabled and edited connections stay offline and secrets remain paired',
    (t) async {
      setup(t, const Size(390, 844));
      await open(t);
      await tap(t, '上传');
      await tap(t, '测试');
      await configure(t);
      expect(jsonEncode(model.prefs), isNot(contains('test-value')));
      await close(t);
      await open(t);
      final field = find.byType(TextField).last;
      expect(t.widget<TextField>(field).obscureText, isTrue);
      expect(t.widget<TextField>(field).controller!.text, 'test-value');
      expect(network.requests, isEmpty);
      await tap(t, '测试');
      expect(find.text('连接正常 云端版本 0 云端为空'), findsOneWidget);
      expect(network.calls, hasLength(1));
      expect(network.sent.first['Authorization'], 'Bearer test-value');
      await tap(t, '上传');
      expect(find.text('确认上传'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'https://new.example');
      await t.pumpAndSettle();
      expect(find.text('确认上传'), findsNothing);
      expect(find.text('尚未测试'), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      await close(t);
      final saved = CloudMcpConfig.read(
        await store.read(CloudMcpConfig.storageKey),
      );
      expect(saved.address, 'https://new.example');
      expect(saved.token, isEmpty);
      expect(network.commits, 0);
    },
  );

  testWidgets(
    'scroll, cancel, stale local content, and explicit preview confirmation',
    (t) async {
      setup(t, const Size(380, 812));
      network.revision = 9;
      await open(t);
      await configure(t);
      await tap(t, '上传');
      expect(find.textContaining('3 条排课记录并替换当前云端课表'), findsOneWidget);
      expect(network.commits, 0);
      final scroll = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(scroll.maxScrollExtent);
      await t.pumpAndSettle();
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      await tap(t, '取消');
      expect(network.commits, 0);
      await tap(t, '上传');
      model.schedule.courses.removeLast();
      await tap(t, '确认上传');
      expect(network.commits, 0);
      expect(find.text('课表已变化，请重新生成预览'), findsOneWidget);
      await tap(t, '上传');
      await tap(t, '确认上传');
      expect(network.commits, 1);
      expect(find.text('连接正常 云端版本 10 已有课表'), findsOneWidget);
      expect(find.text('确认上传'), findsNothing);
      await close(t);
    },
  );

  for (final size in [const Size(320, 580), const Size(1120, 730)]) {
    testWidgets('a cloud preview remains usable in large text $size', (
      t,
    ) async {
      setup(t, size);
      await open(t, scale: 1.5);
      await configure(t);
      await tap(t, '上传');
      await tap(t, '取消');
      expect(network.commits, 0);
      expect(t.takeException(), isNull);
      await close(t);
    });
  }
}
