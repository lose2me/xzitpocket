import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/updates/controller.dart';
import 'package:xzitpocket/data/updates/release.dart';
import 'package:xzitpocket/domain/values.dart';
import 'support_updates.dart';

void main() {
  late Directory temp;
  late UpdateFixture f;
  late UpdateController ctrl;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('update-');
    f = UpdateFixture(temp);
    ctrl = f.open();
  });
  tearDown(() async {
    ctrl.dispose();
    f.session.close();
    await temp.delete(recursive: true);
  });

  test(
    'numeric release order ignores date suffixes and metadata, handles fourth component',
    () {
      ReleaseVersion version(String value) => ReleaseVersion.parse(value)!;
      expect(version('V3.0.1+3002').compareTo(version('v3.0.1-1225')), 0);
      expect(version('v3.0.1.10').compareTo(version('v3.0.1.2')), isPositive);
      expect(version('3.0.9').compareTo(version('3.0.10')), isNegative);
      expect(version('3.0.1-beta.2').compareTo(version('3.0.1')), isNegative);
      for (final invalid in [
        'stable',
        '3.1...',
        '3.11/../x',
        'v3.0.1/',
        'v3.1\\test',
        'v30.00 #1',
      ]) {
        expect(ReleaseVersion.parse(invalid), isNull);
      }
      expect(
        releaseNotes('### 更新说明\r\n* **改进 UI**<br/>2、 修正\n# Release Notes'),
        ['改进 UI', '修正'],
      );
    },
  );

  test(
    'store and asset URLs stay on authenticated origins with no credentials',
    () async {
      for (final bad in [
        'https://github.com.attacker.test/app',
        'https://me@github.com/app',
        'http://github.com/app',
        'https://127.0.0.1/a',
        'https://github.com:1234/release',
      ]) {
        expect(ReleaseSource.github.allows(Uri.parse(bad)), isFalse);
      }
      expect(
        ReleaseSource.github.allows(
          Uri.parse('https://release-assets.githubusercontent.com/path'),
        ),
        isTrue,
      );
      final prefs = ['arm64-v8a', 'armeabi-v7a'];
      PackageAsset? choose(List<Json> a) =>
          PackageAsset.choose(ReleaseSource.github, a, prefs);
      final pick = choose([
        package('x86_64'),
        package('universal'),
        package('armeabi-v7a'),
        package('arm64-v8a'),
      ]);
      expect(pick!.url.path, endsWith('arm64-v8a-release.apk'));
      expect(pick.sha256, 'a' * 64);
      expect(
        choose([
          package('x86'),
          package('debug'),
          package('arm64-v8a', sha: 'bad'),
          package('arm64', bytes: PackageAsset.maxSize + 1),
        ]),
        isNull,
      );
      await expectLater(
        const Network().download(
          Uri.parse('http://localhost/test'),
          File('${temp.path}/test'),
          allowed: (_) => true,
          bytes: 1,
          progress: (_) {},
        ),
        throwsFormatException,
      );
      expect(await temp.list().toList(), isEmpty);
    },
  );

  test(
    'daily checks coalesce and retry on failure without consuming the day or discarding an available update',
    () async {
      f.server.reply = (_) => throw const SocketException('offline');
      expect(await ctrl.check(), isFalse);
      expect(f.saved, 0);
      f.server.reply = (_) => [
        release('v3.2.1.1'),
        release('v4.9.4', draft: true),
        release('v3.0.2', prerelease: true),
        release('v3.0.1-1209'),
        release('v2.2.4'),
      ];
      expect(
        await Future.wait([ctrl.check(), ctrl.check()]),
        everyElement(isTrue),
      );
      expect(f.server.requests, hasLength(2));
      expect(ctrl.release!.version.tag, 'v3.0.1-1209');
      expect(ctrl.needsPrompt, isTrue);
      expect(f.server.device.reads, 0);
      await ctrl.check();
      expect(f.server.requests, hasLength(2));
      ctrl.dispose();
      ctrl = f.open();
      await ctrl.check();
      expect(ctrl.stage, UpdateStage.available);
      expect(f.server.requests, hasLength(2));
      ctrl.ignore();
      expect(ctrl.needsPrompt, isFalse);
      f.now = f.now.add(const Duration(hours: 4));
      f.server.reply = (_) => {'error': 'offline'};
      expect(await ctrl.check(), isFalse);
      expect(ctrl.release!.version.tag, 'v3.0.1-1209');
      f.server.reply = (_) => [release('v3.0.2')];
      await ctrl.check();
      expect(ctrl.needsPrompt, isTrue);
      ctrl.setReminders(false);
      expect(ctrl.needsPrompt, isFalse);
      ctrl.setAutomatic(false);
      expect(await ctrl.check(), isFalse);
      expect(f.server.requests, hasLength(4));
      f.server.reply = (_) => [release('v2.2.4')];
      expect(await ctrl.check(manual: true), isTrue);
      expect(ctrl.release, isNull);
      expect(f.server.requests, hasLength(5));
    },
  );

  test(
    'changing channel or revoking consent discards a stale response',
    () async {
      final pending = Completer<Object>();
      final began = Completer<void>();
      f.server.reply = (_) {
        began.complete();
        return pending.future;
      };
      final check = ctrl.check();
      await began.future;
      ctrl.setBeta(true);
      f.server.reply = (_) => [
        release('v3.2.0.2', prerelease: true),
        release('v3.1.0'),
      ];
      await ctrl.check();
      pending.complete([release('v3.1.0')]);
      expect(await check, isFalse);
      expect(ctrl.release!.version.tag, 'v3.2.0.2');
      f.session.close();
      expect(await ctrl.check(manual: true), isFalse);
      expect(await ctrl.download(), isFalse);
      expect(f.server.requests, hasLength(2));
    },
  );

  test(
    'cancellation drops partial files and cannot overwrite a retry',
    () async {
      await ctrl.check();
      final pause = Completer<void>();
      f.server.pending = pause;
      final canceled = ctrl.download();
      await f.server.began.future;
      expect(ctrl.stage, UpdateStage.downloading);
      expect(ctrl.percent, 50);
      ctrl.cancelDownload();
      expect(ctrl.stage, UpdateStage.available);
      f.server.pending = null;
      expect(await ctrl.download(), isTrue);
      pause.complete();
      expect(await canceled, isFalse);
      expect(ctrl.stage, UpdateStage.ready);
      expect(ctrl.percent, 100);
      expect(await temp.list().toList(), isEmpty);
      expect(f.device.verified.last, containsPair('sha256', 'a' * 64));
      expect(f.device.installs, isEmpty);
      f.device.response = 'permission';
      expect(await ctrl.install(), 'permission');
      expect(ctrl.stage, UpdateStage.ready);
      f.device.response = 'invalid';
      expect(await ctrl.install(), 'invalid');
      expect(ctrl.stage, UpdateStage.available);
      expect(f.device.installs.last['version'], '3.0.1');
      expect(f.device.installs.last, isNot(contains('partial')));
    },
  );

  test(
    'a cached package is rechecked after startup, invalid packages never install',
    () async {
      await ctrl.check();
      f.device.valid = false;
      expect(await ctrl.download(), isFalse);
      expect(await ctrl.install(), 'invalid');
      expect(f.device.installs, isEmpty);
      f.device.valid = true;
      expect(await ctrl.download(), isTrue);
      ctrl.dispose();
      ctrl = f.open();
      await ctrl.load();
      expect(ctrl.stage, UpdateStage.ready);
      expect(await ctrl.install(), 'started');
      expect(f.server.downloads, hasLength(2));
    },
  );

  test('store-only platforms never download APKs', () async {
    f.device.storeOnly = true;
    await ctrl.check();
    expect(ctrl.storeOnly, isTrue);
    expect(await ctrl.download(), isFalse);
    expect(f.server.downloads, isEmpty);
    expect(await ctrl.openStore(), isTrue);
    expect(f.device.stores, 1);
  });
}
