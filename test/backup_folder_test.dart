import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/backup_folder.dart';
import 'package:xzitpocket/data/backups.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/backup.dart';
import 'package:xzitpocket/ui/backup_history.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

class _Host extends Device {
  int generation = 0;
  bool multiple = false;
  String? selected;
  bool granted = false, cancelled = false, revoked = false, supported = true;
  final entries = <String, Uint8List>{};
  final public = <String, Uint8List>{};
  bool downloads = false;
  final actions = <String>[];

  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    expect(method, 'backupFolder');
    final data = args as Map;
    expect(data.containsKey('path'), isFalse);
    final action = data['action'] as String;
    actions.add(action);
    if (!supported) return null;
    if (action == 'choose' && multiple) {
      return {
            'choices': {'a': 'Spring', 'b': 'Autumn'},
          }
          as T;
    }
    if (action == 'confirm') {
      if (data['choice'] == '') return null;
      selected = data['choice'];
    }
    if (action == 'choose' || action == 'confirm') {
      if (cancelled) return null;
      generation++;
      granted = true;
      revoked = false;
    }
    if (action == 'status' || action == 'choose' || action == 'confirm') {
      return {
            if (downloads) 'downloads': 'Download/Neixo_Schedule',
            if (granted) ...{
              'id': 'id$generation',
              'label': 'Archive $generation',
            },
          }
          as T;
    }
    final isPublic = downloads && data['id'] == 'downloads';
    if (!isPublic) {
      if (!granted || data['id'] != 'id$generation') {
        throw PlatformException(code: 'STALE');
      }
      if (action == 'forget') {
        granted = false;
        return true as T;
      }
      if (revoked) {
        throw PlatformException(code: 'DENIED', message: 'private/content/uri');
      }
    }
    final entries = isPublic ? public : this.entries;
    if (action == 'list') return entries.keys.toList() as T;
    final name = data['name'] as String;
    if (action == 'read') return entries[name] as T?;
    if (action == 'remove') return (entries.remove(name) != null) as T;
    expect(action, 'write');
    expect(entries.containsKey(name), isFalse);
    entries[name] = data['bytes'] as Uint8List;
    return true as T;
  }
}

void main() {
  test('multiple temporary grants require an explicit, valid choice', () async {
    final host = _Host()..multiple = true;
    expect(await FolderBackups.choose(host), isNull);
    expect(
      await FolderBackups.choose(host, chooseFrom: (_) async => 'outside'),
      isNull,
    );
    expect(
      await FolderBackups.choose(host, chooseFrom: (_) async => null),
      isNull,
    );
    expect(host.granted, isFalse);
    final chosen = await FolderBackups.choose(
      host,
      chooseFrom: (labels) async {
        expect(labels.values, ['Spring', 'Autumn']);
        return 'b';
      },
    );
    expect(chosen, isNotNull);
    expect(host.selected, 'b');
    expect(host.generation, 1);
    expect(host.actions.where((action) => action == 'confirm'), hasLength(4));
  });

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  test(
    'scope is local, picker cancellation and stale handles never redirect writes',
    () async {
      final host = _Host();
      expect((await FolderBackups.status(host)).folder, isNull);
      final first = (await FolderBackups.choose(host))!;
      final name = await first.create(Archive(Library()));
      expect(utf8.decode(host.entries[name]!), isNot(contains('Archive 1')));
      final restored = (await FolderBackups.status(host)).folder!;
      expect(restored.label, 'Archive 1');
      expect(await restored.list(), [name]);
      host.cancelled = true;
      expect(await FolderBackups.choose(host), isNull);
      expect((await first.read(name)).single, isFalse);
      host.cancelled = false;
      final second = (await FolderBackups.choose(host))!;
      await expectLater(first.remove(name), throwsA(isA<PlatformException>()));
      await expectLater(
        restored.create(Archive(Library())),
        throwsA(isA<PlatformException>()),
      );
      await second.forget();
      expect(host.entries, hasLength(1));
      expect((await FolderBackups.status(host)).folder, isNull);
    },
  );
  test(
    'legacy recognition, ordering, payload validation and flat names',
    () async {
      final host = _Host();
      final selected = (await FolderBackups.choose(host))!;
      const foreign = 'report_20261221_135954.json';
      const full = '全部备份_恢复前_20261012_103433.json';
      const old = '短学期_20261212_105000.json';
      host.entries.addAll({
        'plain.json': utf8.encode('{}'),
        '../backup_20261211_195454.json': utf8.encode('{}'),
        foreign: utf8.encode('{"unrelated":true}'),
        full: utf8.encode(
          Archive(
            Library(
              schedules: [
                Schedule(),
                Schedule(name: '次学期'),
              ],
            ),
          ).encode(),
        ),
        old: utf8.encode('{"schedule_name":"短学期","courses":[]}'),
      });
      expect(await selected.list(), [old, full]);
      expect(selected.hint(full)?.count, 2);
      expect(isRollback(full), isTrue);
      expect((await selected.read(old)).single, isTrue);
      await expectLater(selected.remove(foreign), throwsFormatException);
      expect(host.actions, isNot(contains('remove')));
      expect(host.entries.containsKey(foreign), isTrue);
      for (final name in [
        '../$old',
        'a/$old',
        'a\\$old',
        '.$old',
        'arbitrary.json',
        '$old\n',
      ]) {
        final before = host.actions.length;
        await expectLater(selected.read(name), throwsFormatException);
        expect(host.actions.length, before);
      }
      await selected.remove(old);
      expect(host.entries.containsKey(old), isFalse);
    },
  );
  test(
    'only full snapshots can mirror, either store survives a partial failure',
    () async {
      final left = _Host(), right = _Host();
      final disk = (await FolderBackups.choose(left))!,
          cloud = (await FolderBackups.choose(right))!;
      final library = Library();
      final data = Archive(library);
      Future<({BackupWrite? local, BackupWrite? cloud})> mirror() =>
          BackupDestination.both.save(data, local: disk, cloud: cloud);
      final saved = await mirror();
      expect(
        left.entries[saved.local!.name!],
        right.entries[saved.cloud!.name!],
      );
      right.revoked = true;
      final justDisk = await mirror();
      expect(justDisk.local!.name, isNotNull);
      expect(justDisk.cloud!.error, isA<PlatformException>());
      left.revoked = true;
      final neither = await mirror();
      expect(neither.local!.error, isA<PlatformException>());
      expect(neither.cloud!.error, isA<PlatformException>());
      right.revoked = false;
      final justCloud = await mirror();
      expect(justCloud.cloud!.name, isNotNull);
      expect(justCloud.local!.error, isA<PlatformException>());
      await expectLater(
        BackupDestination.both.save(
          Archive(library, single: true),
          local: disk,
          cloud: cloud,
        ),
        throwsArgumentError,
      );
      expect(left.entries, hasLength(2));
      expect(right.entries, hasLength(2));
    },
  );
  test(
    'rollback snapshots are distinguished from explicit local backups',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final store = LocalBackups(root);
      final saved = await store.create(Archive(Library()), rollback: true);
      expect(isRollback(saved), isTrue);
      expect(backupHint(saved)?.count, 1);
      expect((await store.read(saved)).library.schedules, hasLength(1));
      final link = Link('${root.path}/backups/backup_20261011_103011.json');
      await link.create('${root.path}/backups/$saved');
      expect(await store.list(), [saved]);
      await expectLater(
        store.read(link.uri.pathSegments.last),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  testWidgets('manual backups use Downloads until a custom folder is chosen', (
    t,
  ) async {
    setup(t, const Size(650, 1260));
    final host = _Host()..downloads = true;
    final m = AppModel(device: host, persistent: false);
    addTearDown(m.dispose);
    await show(t, m, const BackupPage());
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final row = find.text(label).last;
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
    }

    expect(host.public, isEmpty);
    expect(find.text('将写入本机存储'), findsOneWidget);
    expect(
      find.text('未授权，备份仍保存到 Download/Neixo_Schedule，重装后需重新授权才能自动读取'),
      findsOneWidget,
    );
    await tap('备份到');
    expect(find.text('云端'), findsOneWidget);
    expect(find.text('两者都'), findsOneWidget);
    expect(find.text('选择其他位置'), findsNothing);
    await tap('本机');
    await tap('立即备份');
    expect(find.text('本机：备份成功'), findsOneWidget);
    expect(host.public, hasLength(1));
    expect(host.entries, isEmpty);
    await tap('备份文件夹');
    expect(find.textContaining('1 张课表 本机'), findsOneWidget);
    await tap('立即备份');
    expect(host.entries, hasLength(1));
    expect(host.public, hasLength(1));
    await tap('备份文件夹');
    await tap('停止使用此文件夹');
    expect(find.textContaining('Download/Neixo_Schedule'), findsWidgets);
    await tap('确定');
    await tap('立即备份');
    expect(host.entries, hasLength(1));
    expect(host.public, hasLength(2));
    await close(t);
  });

  testWidgets('a revoked grant never redirects a write to Downloads', (
    t,
  ) async {
    setup(t, const Size(630, 1100));
    final host = _Host()..downloads = true;
    await FolderBackups.choose(host);
    host.revoked = true;
    final m = AppModel(device: host, persistent: false);
    addTearDown(m.dispose);
    await show(t, m, const BackupPage());
    await t.pumpAndSettle();
    await t.tap(find.text('立即备份'));
    await t.pumpAndSettle();
    expect(host.public, isEmpty);
    expect(host.entries, isEmpty);
    expect(find.text('请重新选择备份文件夹'), findsWidgets);
    await close(t);
  });

  testWidgets(
    'choose without writing, then save, cancel replacement, disconnect without deletion',
    (t) async {
      setup(t, const Size(720, 1100));
      final host = _Host();
      final m = AppModel(device: host, persistent: false);
      addTearDown(m.dispose);
      await show(t, m, const BackupPage());
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final row = find.text(label).last;
        await t.ensureVisible(row);
        await t.pumpAndSettle();
        await t.tap(row);
        await t.pumpAndSettle();
      }

      await tap('备份文件夹');
      expect(host.actions, contains('choose'));
      expect(host.entries, isEmpty);
      expect(find.text('已授权 Archive 1'), findsOneWidget);
      await tap('立即备份');
      expect(host.entries, hasLength(1));
      expect(find.textContaining('1 张课表 Archive 1'), findsOneWidget);
      host.cancelled = true;
      await tap('备份文件夹');
      await tap('更换备份文件夹');
      expect(host.granted, isTrue);
      expect(host.generation, 1);
      await tap('备份文件夹');
      await tap('停止使用此文件夹');
      await tap('确定');
      expect(host.granted, isFalse);
      expect(host.entries, hasLength(1));
      expect(find.text('暂无备份记录'), findsOneWidget);
      await close(t);
    },
  );
  testWidgets(
    'revoked grants remain manageable without silent destination change',
    (t) async {
      setup(t, const Size(620, 1150));
      final host = _Host();
      final folder = (await FolderBackups.choose(host))!;
      await folder.create(Archive(Library()));
      host.revoked = true;
      final m = AppModel(device: host, persistent: false);
      addTearDown(m.dispose);
      await show(t, m, const BackupPage());
      await t.pumpAndSettle();
      expect(find.text('请重新选择备份文件夹'), findsOneWidget);
      await t.tap(find.text('立即备份'));
      await t.pumpAndSettle();
      expect(host.actions.last, 'write');
      expect(host.entries, hasLength(1));
      expect(find.textContaining('private/content'), findsNothing);
      await close(t);
    },
  );
  testWidgets(
    'backup recency uses local dates and includes the last day of each range',
    (t) async {
      setup(t, const Size(350, 710));
      final m = fixture();
      addTearDown(m.dispose);
      for (final (age, title, status) in [
        (0, '今天已备份', '已保护'),
        (1, '昨天备份', '已保护'),
        (2, '2 天前备份', '建议备份'),
        (7, '7 天前备份', '建议备份'),
        (8, '8 天前备份', '备份较旧'),
      ]) {
        final stamp = m.today.addDays(-age).at(1439);
        await show(
          t,
          m,
          Scaffold(
            body: BackupStatus(
              latest: backupName(stamp),
              local: 1,
              cloud: 2,
              refresh: () {},
            ),
          ),
        );
        expect(find.text(title), findsOneWidget);
        expect(find.text(status), findsOneWidget);
        expect(
          find.textContaining('23:59:00\n本机 1 份 / 云端 2 份'),
          findsOneWidget,
        );
      }
      await close(t);
    },
  );

  testWidgets(
    'history reveals only the five newest rows and keeps the selected file across the action menu',
    (t) async {
      setup(t, const Size(440, 900));
      final m = fixture();
      addTearDown(m.dispose);
      final host = _Host();
      final folder = (await FolderBackups.choose(host))!;
      final names = List.generate(7, (i) => backupName(m.today.addDays(-i)));
      final actions = <(String, Backups, BackupAction)>[];
      await show(
        t,
        m,
        Scaffold(
          body: BackupHistory(
            [for (final name in names) (name, folder)],
            onAction: (file, store, action) =>
                actions.add((file, store, action)),
          ),
        ),
      );
      expect(find.textContaining('Archive 1'), findsNWidgets(5));
      expect(find.text(backupLabel(names.last)), findsNothing);
      final start = t.getSize(find.byType(BackupHistory)).height;
      await t.tap(find.text('查看全部 7 份记录'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      final middle = t.getSize(find.byType(BackupHistory)).height;
      expect(middle, greaterThan(start));
      await t.pumpAndSettle();
      expect(t.getSize(find.byType(BackupHistory)).height, greaterThan(middle));
      await t.tap(find.text(backupLabel(names.last)));
      await t.pumpAndSettle();
      await t.tap(find.text('另存为文件'));
      await t.pumpAndSettle();
      expect(actions, [(names.last, folder, BackupAction.export)]);
      await t.tap(find.text('收起'));
      await t.pumpAndSettle();
      expect(find.textContaining('Archive 1'), findsNWidgets(5));
      await close(t);
    },
  );

  testWidgets(
    'single backup uses the chosen schedule literally instead of translating its name',
    (t) async {
      setup(t, const Size(406, 940));
      final host = _Host();
      await FolderBackups.choose(host);
      final m = AppModel(
        device: host,
        persistent: false,
        preferences: {'language': 4},
      );
      addTearDown(m.dispose);
      final second = Schedule(name: '设置');
      m.library.schedules.add(second);
      await show(t, m, const BackupPage());
      await t.pumpAndSettle();
      final context = t.element(find.byType(BackupPage));
      Future<void> tap(String label) async {
        await t.tap(find.text(label).last);
        await t.pumpAndSettle();
      }

      await tap(context.tr('备份模式'));
      await tap(context.tr('单独课表'));
      await tap(context.tr('选择课表'));
      expect(find.text('设置'), findsOneWidget);
      await tap('设置');
      await tap(context.tr('立即备份'));
      final archive = Archive.decode(utf8.decode(host.entries.values.single));
      expect(archive.single, isTrue);
      expect(archive.library.schedules.single.name, '设置');
      await close(t);
    },
  );

  testWidgets('unsupported system folder still offers save as and import', (
    t,
  ) async {
    setup(t, const Size(720, 1100));
    final m = AppModel(device: _Host()..supported = false, persistent: false);
    addTearDown(m.dispose);
    await show(t, m, const BackupPage());
    await t.pumpAndSettle();
    expect(find.text('另存为文件'), findsOneWidget);
    expect(find.text('备份文件夹'), findsNothing);
    expect(find.text('从文件恢复'), findsOneWidget);
    await close(t);
  });
}
