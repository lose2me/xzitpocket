import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_import.dart';
import 'support.dart';

class _Files extends Device {
  int reads = 0;
  final next = Completer<String?>();
  @override
  Future<String?> takeScheduleDocument() {
    reads++;
    return next.future;
  }
}

const _file = '''BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:file
SUMMARY:线性代数
DTSTART:20261222T080000
DTEND:20261222T084500
END:VEVENT
END:VCALENDAR''';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  late _Files files;
  late AppModel model;
  late IncomingSchedulePrompt inbox;
  late BuildContext home;
  Future<void> open(WidgetTester t, {bool accepted = true}) async {
    setup(t, const Size(390, 800));
    files = _Files();
    inbox = IncomingSchedulePrompt()..request();
    model = AppModel(
      device: files,
      persistent: false,
      preferences: {
        'onboarded': true,
        if (accepted) 'consentVersion': NexioSession.policyVersion,
      },
    );
    addTearDown(model.dispose);
    await show(
      t,
      model,
      Scaffold(
        body: Builder(
          builder: (c) {
            home = c;
            return const Text('home');
          },
        ),
      ),
    );
  }

  Future<void> wait(WidgetTester t, bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await t.pump(const Duration(milliseconds: 16));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await t.pumpAndSettle();
    expect(ready(), isTrue);
  }

  testWidgets(
    'no read without consent, two resume signals consume the grant only once',
    (t) async {
      await open(t, accepted: false);
      await inbox.present(home);
      expect(files.reads, 0);
      expect(inbox.pending, isTrue);
      model.prefs['consentVersion'] = NexioSession.policyVersion;
      final shown = inbox.present(home);
      await inbox.present(home);
      files.next.complete(_file);
      await wait(t, () => find.text('确定导入').evaluate().isNotEmpty);
      expect(files.reads, 1);
      expect(model.schedule.courseCount, 0);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      await shown;
      await inbox.present(home);
      expect(find.byType(DialogPanel), findsNothing);
      expect(model.schedule.courseCount, 0);
      expect(files.reads, 1);
      await close(t);
    },
  );

  testWidgets(
    'a WakeUp JSON file opened through the system waits for confirmation',
    (t) async {
      await open(t);
      final active = model.schedule;
      final shown = inbox.present(home);
      files.next.complete('''{}
[]
{"tableName":"春季"}
[{"courseName":"统计学","id":3}]
[{"id":3,"day":2,"startWeek":1,"endWeek":2}]''');
      await wait(t, () => find.text('确定导入').evaluate().isNotEmpty);
      expect(find.textContaining('WakeUp 课表文件导入'), findsOneWidget);
      expect(find.text('春季'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      await shown;
      expect(model.schedule, same(active));
      expect(model.library.schedules, hasLength(1));
      expect(inbox.pending, isFalse);
      await close(t);
    },
  );

  testWidgets(
    'a pushed editor delays the preview but does not consume a second grant',
    (t) async {
      await open(t);
      final shown = inbox.present(home);
      final nav = Navigator.of(home);
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('editing')),
        ),
      );
      await t.pumpAndSettle();
      files.next.complete(_file);
      await wait(t, () => !inbox.busy);
      await shown;
      expect(inbox.pending, isTrue);
      expect(find.text('editing'), findsOneWidget);
      expect(find.byType(DialogPanel), findsNothing);
      nav.pop();
      await t.pumpAndSettle();
      final reopened = inbox.present(home);
      await t.pumpAndSettle();
      expect(find.text('ICS导入课表'), findsOneWidget);
      await t.tap(find.text('确定导入'));
      await t.pumpAndSettle();
      await reopened;
      expect(model.schedule.courses.single.name, '线性代数');
      expect(inbox.pending, isFalse);
      expect(files.reads, 1);
      await close(t);
    },
  );

  testWidgets(
    'denied grant cannot reveal a provider URI or replace any schedule',
    (t) async {
      await open(t);
      final previous = model.schedule;
      final shown = inbox.present(home);
      files.next.completeError(
        PlatformException(code: 'IO', message: 'content://private/id'),
      );
      await t.pumpAndSettle();
      await shown;
      expect(inbox.pending, isFalse);
      expect(model.schedule, same(previous));
      expect(find.textContaining('content://'), findsNothing);
      expect(find.textContaining('无法读写文件'), findsOneWidget);
      await close(t);
    },
  );
}
