import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/backups.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/webdav_settings.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/backup.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/webdav.dart';
import 'support.dart';
import 'support_webdav.dart';

const root = '/dav/NexioSchedule/backups/';
const latest = 'backup_20261221_124505.json';
const listing =
    '''<d:multistatus xmlns:d="DAV:">
<d:response><d:href>${root}backup_20261220_120000.json</d:href></d:response>
<d:response><d:href>https://untrusted.example/${root}backup_20261231_124505.json</d:href></d:response>
<d:response><d:href>$root$latest</d:href></d:response>
</d:multistatus>''';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  late BackupVault vault;
  late BackupNetwork net;
  late AppModel app;
  late WebDavSettings profile;
  void initialize() {
    vault = BackupVault();
    net = BackupNetwork();
    app = AppModel(device: vault, persistent: false, clock: () => monday);
    profile = WebDavSettings(app.secrets);
    addTearDown(app.dispose);
  }

  Future<void> start(
    WidgetTester t, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    initialize();
    setup(t, size);
    await show(
      t,
      app,
      WebDavPage(settings: profile, transport: net),
      scale: scale,
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> fill(WidgetTester t) async {
    final fields = find.byType(TextField);
    await t.enterText(fields.at(2), 'private-login');
    await t.enterText(fields.at(3), 'private-secret');
    await t.pumpAndSettle();
  }

  testWidgets(
    'default path, probe, protected record and invalidation after editing the server',
    (t) async {
      await start(t);
      expect(find.text('https://dav.jianguoyun.com/dav/'), findsOneWidget);
      expect(find.text('NexioSchedule/backups'), findsOneWidget);
      expect(find.text('请先配置服务器信息'), findsOneWidget);
      expect(net.requests, isEmpty);
      await fill(t);
      expect(
        t.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue,
      );
      await tap(t, find.byTooltip('测试连接'));
      expect(net.requests.single.depth, '0');
      expect(net.requests.single.url.path, root);
      expect(find.byTooltip('已连接'), findsOneWidget);
      expect(find.text('连接成功'), findsOneWidget);
      expect(vault.record, contains('private-secret'));
      final serialized = jsonEncode([app.prefs, Archive(app.library).encode()]);
      expect(serialized, isNot(contains('private-')));
      await t.enterText(find.byType(TextField).first, 'https://new.example/');
      await t.pumpAndSettle();
      expect(profile.verified, isFalse);
      expect(profile.fields.password, isEmpty);
      expect(find.byTooltip('测试连接'), findsOneWidget);
      expect(net.requests, hasLength(1));
      await close(t);
    },
  );

  testWidgets(
    'a failed test is visible without leaving the form or persisting a verified account',
    (t) async {
      await start(t);
      await fill(t);
      net.answer = (_) => throw NetworkStatus(403);
      await tap(t, find.byTooltip('测试连接'));
      expect(find.text('无访问权限，请检查账号权限或备份路径'), findsOneWidget);
      expect(profile.verified, isFalse);
      expect(find.text('private-login'), findsOneWidget);
      expect(find.byTooltip('测试连接'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'latest cloud preview uses a single download and cancellation keeps the library intact',
    (t) async {
      await start(t);
      await fill(t);
      final before = app.library;
      final imported = Archive(
        Library(schedules: [Schedule(name: '云端新学期')]),
        single: true,
      ).encode();
      net.answer = (uri) => uri.path == root ? listing : imported;
      await tap(t, find.text('立即恢复'));
      expect(net.requests.map((r) => r.method), ['PROPFIND', 'GET']);
      expect(net.requests.last.url.path, '$root$latest');
      expect(find.textContaining('2026-12-21 12:45:05'), findsOneWidget);
      expect(find.textContaining('云端新学期'), findsOneWidget);
      await tap(t, find.text('取消'));
      expect(app.library, same(before));
      expect(profile.lastOperation, isNull);
      await tap(t, find.text('立即恢复'));
      net.answer = (_) => throw NetworkStatus(503);
      await tap(t, find.text('恢复'));
      expect(net.requests.where((r) => r.method == 'GET'), hasLength(2));
      expect(app.schedule.name, '云端新学期');
      expect(profile.lastOperation, monday);
      await close(t);
    },
  );

  testWidgets(
    'full cloud restore saves the previous schedule locally before applying the reviewed file',
    (t) async {
      final dir = await t.runAsync(
        () => Directory.systemTemp.createTemp('backup-webdav-test'),
      );
      await start(t);
      app.files = dir;
      addTearDown(() => dir!.delete(recursive: true));
      final old = app.schedule.name;
      await fill(t);
      final imported = Archive(
        Library(schedules: [Schedule(name: '新学期')]),
      ).encode();
      net.answer = (uri) => uri.path == root ? listing : imported;
      await tap(t, find.text('立即恢复'));
      await tap(t, find.text('覆盖恢复'));
      for (var i = 0; i < 100 && app.schedule.name == old; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump(const Duration(milliseconds: 10));
      }
      await t.pumpAndSettle();
      expect(app.schedule.name, '新学期');
      expect(net.requests, hasLength(2));
      await t.runAsync(() async {
        final local = LocalBackups(dir!);
        final file = (await local.list()).single;
        expect(isRollback(file), isTrue);
        expect((await local.read(file)).library.active.name, old);
      });
      await close(t);
    },
  );

  testWidgets(
    'disconnect invalidates a pending listing and keeps the local destination',
    (t) async {
      initialize();
      setup(t, const Size(460, 1100));
      await show(t, app, BackupPage(transport: net));
      await t.pumpAndSettle();
      await tap(t, find.text('WebDAV 云同步'));
      await fill(t);
      await tap(t, find.byTooltip('测试连接'));
      final delayed = Completer<String>();
      net.answer = (_) => delayed.future;
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(net.requests.last.depth, '1');
      expect(find.text('将写入本机存储'), findsOneWidget);
      await tap(t, find.text('断开连接'));
      expect(vault.record, isNull);
      delayed.complete(listing);
      await t.pumpAndSettle();
      expect(find.textContaining('云端 0 份'), findsOneWidget);
      expect(find.text('断开连接'), findsNothing);
      expect(find.textContaining('2026/12/21'), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'changing the left category during WebDAV setup saves the draft once',
    (t) async {
      initialize();
      setup(t, const Size(1120, 920));
      await show(t, app, const SettingsPage());
      await t.pumpAndSettle();
      await tap(t, find.text('备份与同步'));
      await tap(t, find.text('WebDAV 云同步'));
      final username = find.byWidgetPredicate(
        (w) => w is EntryField && w.label == '用户名',
      );
      await t.enterText(
        find.descendant(of: username, matching: find.byType(TextField)),
        'draft-user',
      );
      await tap(t, find.text('课程提醒').hitTestable());
      expect(find.byType(WebDavPage), findsNothing);
      expect(vault.writes, 1);
      expect(vault.record, contains('draft-user'));
      await close(t);
    },
  );

  testWidgets('returning from setup cannot trigger a pending upload', (
    t,
  ) async {
    initialize();
    app.prefs['backupDestination'] = 'cloud';
    setup(t, const Size(460, 1100));
    await show(t, app, BackupPage(transport: net));
    await t.pumpAndSettle();
    await tap(t, find.text('立即备份'));
    await fill(t);
    await tap(t, find.byTooltip('测试连接'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(net.requests.map((r) => r.method), ['PROPFIND', 'PROPFIND']);
    expect(find.text('将上传到 WebDAV'), findsOneWidget);
    await tap(t, find.text('立即备份'));
    expect(net.requests.last.method, 'PUT');
    expect(net.requests.where((r) => r.method == 'PUT'), hasLength(1));
    await close(t);
  });

  Future<void> verifiedAccount() async {
    initialize();
    profile.edit((
      server: 'https://dav.example/dav/',
      path: 'NexioSchedule/backups',
      user: 'login',
      password: 'secret',
    ));
    profile.setVerified(true);
    await profile.save();
  }

  for (final cloudFails in [false, true]) {
    testWidgets(
      'backup reports both destinations when ${cloudFails ? "both fail" : "only local fails"}',
      (t) async {
        await verifiedAccount();
        // This host has a working WebDAV account but no local directory.
        final model = AppModel(
          device: vault,
          preferences: {'onboarded': true, 'backupDestination': 'both'},
        );
        addTearDown(model.dispose);
        setup(t, const Size(460, 1100));
        await show(t, model, BackupPage(transport: net));
        await t.pumpAndSettle();
        expect(find.text('将同时写入本机和 WebDAV'), findsOneWidget);
        if (cloudFails) net.answer = (_) => throw NetworkStatus(503);
        await tap(t, find.text('立即备份'));
        expect(
          net.requests.where((r) => r.method == 'PUT'),
          hasLength(cloudFails ? 0 : 1),
        );
        final cloud = cloudFails ? '云端：备份失败 服务返回 503' : '云端：备份成功';
        expect(find.text('本机：备份失败 无法读写文件，请检查权限和可用空间\n$cloud'), findsOneWidget);
        await close(t);
      },
    );
  }

  testWidgets(
    'a verified profile reopens from protected storage only when visiting backups',
    (t) async {
      await verifiedAccount();
      final next = AppModel(device: vault, preferences: {'onboarded': true});
      addTearDown(next.dispose);
      net.answer = (_) => listing;
      expect(net.requests, isEmpty);
      setup(t, const Size(460, 1100));
      await show(t, next, BackupPage(transport: net));
      await t.pumpAndSettle();
      expect(net.requests.single.url.host, 'dav.example');
      expect(net.requests.single.method, 'PROPFIND');
      expect(find.textContaining('云端 2 份'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets('narrow pane and large text keep the form scrollable', (t) async {
    await start(t, size: const Size(320, 568), scale: 1.6);
    await t.scrollUntilVisible(
      find.text('备份与恢复说明'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await t.drag(find.byType(CustomScrollView), const Offset(0, -480));
    await t.pumpAndSettle();
    final note = find.textContaining('可预览最新的云端备份');
    expect(
      t.getBottomLeft(note).dy,
      lessThanOrEqualTo(t.getTopLeft(find.text('立即恢复')).dy),
    );
    expect(t.takeException(), isNull);
    await close(t);
  });
}
