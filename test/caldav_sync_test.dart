import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/caldav_settings.dart';
import 'package:xzitpocket/data/local_snapshot.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'support_caldav.dart';

void main() {
  late DavFixture f;
  setUp(() {
    f = DavFixture();
  });
  tearDown(() => f.app.dispose());
  test(
    'manual preview is read-only and confirmation can only apply once',
    () async {
      await f.activate(hours: 0);
      await f.sync.resume();
      expect(f.vault.reads, 0);
      final plan = await f.sync.preview();
      expect(f.app.schedule.courses, isEmpty);
      expect(f.sync.history.last, 0);
      await f.sync.apply(plan);
      expect(f.app.schedule.weeks, 3);
      expect(f.app.schedule.courses.single.weeks, {1, 2, 3});
      expect(f.sync.history.counts, [1, 0, 0]);
      expect(f.sync.history.next, isNull);
      await expectLater(f.sync.apply(plan), throwsFormatException);
    },
  );
  test(
    'CalDAV retains a configured split term and imports the final Monday',
    () async {
      final term = f.app.schedule
        ..start = DateTime(2026, 12, 23)
        ..weeks = 3
        ..rules = [const WeekRule(1, 3, 3)];
      f.network.reply = () =>
          davReport(davLesson.replaceFirst('20261221T', '20270118T'));
      await f.activate();
      final plan = await f.sync.preview();
      expect(plan.preview.occurrences, 1);
      expect(plan.preview.schedule.courses.single.weeks, {3});
      await f.sync.apply(plan);
      expect((term.start, term.weeks), (DateTime(2026, 12, 23), 3));
      expect(term.on(DateTime(2027, 1, 18)).single.title, '英语');
      expect(term.on(DateTime(2027, 1, 25)), isEmpty);
    },
  );
  test(
    'only the protected record contains a login and calendar path, and one operation removes both',
    () async {
      await f.activate();
      final local = await LocalSnapshot(
        f.app.library,
        f.app.prefs,
        {},
      ).encode();
      final exported = Archive(f.app.library).encode();
      for (final value in [
        'dav.example',
        '/term/',
        '秋季课程',
        'test-user',
        'test-password',
      ]) {
        expect(f.vault.record, contains(value));
        expect(local, isNot(contains(value)));
        expect(exported, isNot(contains(value)));
      }
      expect((await f.sync.restore())!.calendar.url, f.source.calendar.url);
      final old = f.vault.record;
      await f.sync.bind(f.source, f.app.schedule);
      f.vault.record = old;
      expect(await f.sync.restore(), isNull);
      await f.sync.resume();
      expect(f.network.methods, isEmpty);
      await f.sync.clear();
      expect(f.vault.record, isNull);
      expect(f.sync.history.key, isEmpty);
      expect(f.sync.target, isNull);
    },
  );
  test(
    'foreground checks obey each interval, skip concurrent requests and handle clock rollback',
    () async {
      await f.activate();
      await Future.wait([f.sync.resume(), f.sync.resume()]);
      expect(f.network.methods, ['REPORT']);
      for (final hours in CalDavHistory.intervals) {
        f.sync.setInterval(hours);
        final next = f.now.add(Duration(hours: hours));
        expect(f.sync.history.next, next.millisecondsSinceEpoch);
        f.now = next.subtract(const Duration(seconds: 1));
        final count = f.network.methods.length;
        await f.sync.resume();
        expect(f.network.methods, hasLength(count));
        f.now = next;
        await f.sync.resume();
        expect(f.network.methods, hasLength(count + 1));
        expect(f.sync.history.counts, [0, 0, 0]);
      }
      f.now = DateTime(2026, 12, 20);
      await f.sync.resume();
      expect(f.sync.history.last, f.now.millisecondsSinceEpoch);
      f.sync.setInterval(0);
      final reads = f.vault.reads;
      f.now = f.now.addDays(60);
      await f.sync.resume();
      expect(f.vault.reads, reads);
    },
  );
  test(
    'failure cooldown does not advance the last success or persist a server error body',
    () async {
      await f.activate();
      f.network.reply = () => throw const HttpException('dav.example/secret');
      await f.sync.resume();
      expect(jsonEncode(f.app.prefs), isNot(contains('secret')));
      expect(
        calDavProblem(const FormatException('private:credential')),
        isNot(contains('credential')),
      );
      expect(f.sync.history.last, 0);
      expect(f.sync.history.failure, isNotEmpty);
      f.now = f.now.add(const Duration(minutes: 9));
      f.network.reply = () => davReport();
      await f.sync.resume();
      expect(f.network.methods, hasLength(1));
      f.now = f.now.add(const Duration(minutes: 1));
      await f.sync.resume();
      expect(f.network.methods, hasLength(2));
      expect(f.sync.history.failure, isEmpty);
      expect(f.sync.history.last, f.now.millisecondsSinceEpoch);
    },
  );
  test(
    'disabled, revoked and editing sessions never start a scheduled read',
    () async {
      await f.activate();
      f.sync.editing(true);
      await f.sync.resume();
      f.sync.editing(false);
      await f.app.revoke();
      expect(f.sync.history.hours, 0);
      await f.sync.resume();
      await expectLater(
        f.sync.discover('dav.example', 'user', 'pw'),
        throwsFormatException,
      );
      f.app.agree();
      await f.sync.resume();
      expect(f.network.methods, isEmpty);
      expect(f.vault.reads, 0);
    },
  );
  test(
    'target can be renamed or inactive, but never rebounds to a restored or recreated name',
    () async {
      await f.activate();
      final target = f.app.schedule;
      final lib = f.app.library;
      lib.rename(target, '另一个学期');
      lib.add(Schedule(name: '新课表'));
      await f.sync.resume();
      expect(target.courses.single.name, '英语');
      expect(f.app.schedule.courses, isEmpty);
      final snapshot = LocalSnapshot.decode(
        await LocalSnapshot(lib, f.app.prefs, {}).encode(),
      );
      final restarted = AppModel(
        device: f.vault,
        persistent: false,
        data: snapshot.library,
        preferences: snapshot.prefs,
      );
      addTearDown(restarted.dispose);
      final sync = CalDavSync(restarted, f.network);
      expect(sync.target?.name, target.name);
      lib.remove(target);
      lib.add(Schedule(name: target.name));
      f.now = f.now.addDays(1);
      await f.sync.resume();
      expect(f.sync.target, isNull);
      expect(f.network.methods, hasLength(1));
      restarted.restore(Archive(Library.fromJson(snapshot.library.toJson())));
      expect(sync.target, isNull);
    },
  );
  test(
    'missing and partially invalid calendars never remove existing courses unattended',
    () async {
      await f.activate();
      await f.sync.resume();
      final target = f.app.schedule, previous = f.sync.history.last;
      final original = target.courses.single;
      for (final response in [
        davReport(''),
        davReport(
          '''${davLesson.replaceFirst('c\n', 'replacement\n').replaceFirst('英语', '外语')}
BEGIN:VEVENT
UID:c
DTSTART:20261299T080000
SUMMARY:英语
END:VEVENT''',
        ),
      ]) {
        f.now = f.now.addDays(1);
        f.network.reply = () => response;
        await f.sync.resume();
        expect(f.sync.history.last, previous);
        expect(target.courses.single, same(original));
        expect(f.sync.history.failure, isNotEmpty);
      }
    },
  );
  for (final action in [
    'pause',
    'replace',
    'delete',
    'edit',
    'revoke',
    'disable',
  ]) {
    test('a late scheduled result cannot write after $action', () async {
      await f.activate();
      final entry = Completer<void>(), reply = Completer<String>();
      f.network.reply = () {
        entry.complete();
        return reply.future;
      };
      final target = f.app.schedule;
      final job = f.sync.resume();
      await entry.future;
      switch (action) {
        case 'pause':
          f.sync.editing(true);
        case 'replace':
          await f.sync.bind(f.source, target);
        case 'delete':
          await f.sync.clear();
        case 'edit':
          f.app.upsert(Course(name: '保留', day: 3, weeks: [1]));
        case 'revoke':
          await f.app.revoke();
        case 'disable':
          f.sync.setInterval(0);
      }
      reply.complete(davReport());
      await job;
      expect(
        target.courses.map((e) => e.name),
        action == 'edit' ? ['保留'] : <String>[],
      );
      expect(f.sync.history.last, 0);
    });
  }
  test(
    'resetting the target invalidates a pending plan and previous failure cooldown',
    () async {
      await f.activate();
      final old = f.app.schedule;
      f.network.reply = () => throw NetworkStatus(401, digestOnly: true);
      await f.sync.resume();
      expect(f.sync.history.failure, contains('Digest'));
      f.network.reply = () => davReport();
      final plan = await f.sync.preview();
      f.app.library.add(Schedule(name: '另一个'));
      f.sync.setTarget(f.app.schedule);
      await expectLater(f.sync.apply(plan), throwsFormatException);
      await f.sync.resume();
      expect(f.app.schedule.courses.single.name, '英语');
      expect(old.courses, isEmpty);
    },
  );
}
