import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/diagnostics.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/services.dart';

void main() {
  late Directory dir;
  late DiagnosticLog log;
  late DateTime now;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nexio-record-');
    now = DateTime.utc(2026, 12, 22);
    log = DiagnosticLog(dir, () => now);
  });
  tearDown(() async {
    log.dispose();
    await dir.delete(recursive: true);
  });

  Future<String> content() async => utf8.decode(await log.read());
  Future<void> afterRecording(void Function() event) async {
    final done = Completer<void>();
    void onStop() {
      if (!log.active) done.complete();
    }

    log.addListener(onStop);
    event();
    await done.future.timeout(const Duration(seconds: 3));
    log.removeListener(onStop);
  }

  test(
    'a double tap creates a single recording and pauses flush in order',
    () async {
      log.record(LogAction.today);
      log.crash(null);
      expect(await dir.list().toList(), isEmpty);
      await expectLater(log.read(), throwsFormatException);
      final started = log.start('3.0.0', 3001);
      expect(await log.start('other', 1), isFalse);
      expect(await started, isTrue);
      expect(log.canShare, isFalse);
      expect(log.remaining, DiagnosticLog.duration);
      now = now.add(const Duration(milliseconds: 51));
      log.record(LogAction.about);
      log.record(LogAction.pause);
      now = now.add(const Duration(seconds: 3));
      log.record(LogAction.resume);
      log.record(LogAction.week);
      final stopping = log.stop();
      expect(log.canShare, isFalse);
      expect(await log.start('3.0.0', 3001), isFalse);
      expect(await stopping, isTrue);
      expect(await log.stop(), isFalse);
      expect(log.reason, RecordingEnd.manual);
      expect(log.canShare, isTrue);
      expect((await dir.list().toList()).single.path, endsWith('.manual'));
      expect(
        await content(),
        'XZIT Pocket 3.0.0+3001 ${Platform.operatingSystem}\n'
        'start 2026-12-22T00:00:00.000Z\n'
        '51 about\n51 pause\n3051 resume\n3051 week\nend manual\n',
      );
    },
  );

  test(
    'app stack locations survive a crash, raw arguments and paths do not',
    () async {
      await log.start('3.0.0', 3001);
      log.record(LogAction.editCourse);
      final stack = StackTrace.fromString(
        '#0   add(private student name) (package:xzitpocket/ui/editor/course.dart:153:12)\n'
        '#1   throw (file:///Users/person/password.txt:1:2)\n'
        '#2   run (package:third_party/data.dart:77:2)\n'
        '#3   secret-token (package:xzitpocket/data/model.dart:12:7)\n'
        '#4   https://service.invalid/api?key=secret\n',
      );
      await afterRecording(() => log.crash(stack));
      expect(log.reason, RecordingEnd.crash);
      final lines = (await content()).split('\n');
      expect(lines.skip(2), [
        '0 editCourse',
        'package:xzitpocket/ui/editor/course.dart:153:12',
        'package:xzitpocket/data/model.dart:12:7',
        'end crash',
        '',
      ]);
    },
  );

  test(
    'split release stacks keep only the offsets needed by flutter symbolize',
    () async {
      await log.start('3.0.0', 3001);
      final stack = StackTrace.fromString(
        'pid: 12345, tid: 9999, name 1.ui\n'
        'isolate_dso_base: 123456000, vm_dso_base: 0\n'
        '    #00 abs 0000001234567890 virt 000000000093a5c7 _kDartSnapshotText+0x61a5c7\n'
        '#01 abs abcdef _kDartIsolateSnapshotInstructions+0x2134\n'
        '#02 abs abcdef virt 998877 /data/user/app/lib.so\n'
        '#03 abs abcdef virt 112233 _kDartSnapshotText+0x2345?password=secret\n'
        '#04 abs abcdef _kDartSnapshotText+0x1234 /private/name\n'
        'https://example.invalid/#05 abs abcdef _kDartSnapshotText+0x2345\n',
      );
      await afterRecording(() => log.crash(stack));
      expect((await content()).split('\n').skip(2), [
        '#00 abs 0 virt 000000000093a5c7 _kDartSnapshotText+0x61a5c7',
        '#01 abs 0 _kDartIsolateSnapshotInstructions+0x2134',
        'end crash',
        '',
      ]);
    },
  );

  test('a mixed debug and release trace shares the 30 frame limit', () async {
    await log.start('3.0.0', 3001);
    final stack = StackTrace.fromString(
      'package:xzitpocket/main.dart:22:9\n'
              '#01 abs abcdef _kDartIsolateSnapshotInstructions+0x1010\n' *
          20,
    );
    await afterRecording(() => log.crash(stack));
    final text = await content();
    expect('package:xzitpocket/'.allMatches(text), hasLength(15));
    expect('abs 0 '.allMatches(text), hasLength(15));
  });

  test('recording is bounded by time and number of events', () async {
    await log.start('3.0.0', 3001);
    for (var i = 0; i < 800; i++) {
      log.record(LogAction.changeWeek);
    }
    now = now.add(DiagnosticLog.duration);
    await afterRecording(() => log.record(LogAction.today));
    expect(log.remaining, Duration.zero);
    expect(log.reason, RecordingEnd.timeout);
    final text = await content();
    expect('changeWeek'.allMatches(text), hasLength(512));
    expect(text, endsWith('end timeout\n'));
    expect(text, isNot(contains('today')));
  });

  test(
    'lazily closes abandoned files, retains only the last twelve and ignores other files',
    () async {
      final keep = File('${dir.path}/personal.open');
      await keep.writeAsString('unrelated');
      final abandoned = File(
        '${dir.path}/recording-1740000000000000-1234abcd.open',
      );
      await abandoned.writeAsString('start\n123 week\n');
      await Future.wait([log.recover(), log.recover()]);
      expect(log.reason, RecordingEnd.interrupted);
      expect(await content(), 'start\n123 week\nend interrupted\n');
      for (var n = 0; n < 14; n++) {
        now = now.add(const Duration(minutes: 1));
        expect(await log.start('3.0.0', n), isTrue);
        expect(log.canShare, isFalse);
        expect(await log.stop(), isTrue);
      }
      expect(await dir.list().toList(), hasLength(13));
      expect(await keep.readAsString(), 'unrelated');
      final next = DiagnosticLog(dir, () => now);
      addTearDown(next.dispose);
      expect(utf8.decode(await next.read()), contains('3.0.0+13 '));
      expect(next.reason, RecordingEnd.manual);
    },
  );

  test(
    'revoking consent while opening a file cannot leave a recorder running',
    () async {
      final model = AppModel(
        preferences: {
          'onboarded': true,
          'consentVersion': NexioSession.policyVersion,
        },
        persistent: false,
        clock: () => now,
      )..files = dir;
      addTearDown(model.dispose);
      final session = model.session;
      final started = model.diagnostics.start('3.0.0', 3001);
      final revoking = model.revoke();
      expect(session.active, isFalse);
      expect(model.session.active, isFalse);
      await started;
      await revoking;
      expect(model.diagnostics.active, isFalse);
      model.trace(LogAction.settings);
      expect(
        utf8.decode(await model.diagnostics.read()),
        isNot(contains('settings')),
      );
    },
  );
}
