import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/notice.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/notice_prompt.dart';
import 'package:xzitpocket/ui/updates/reminder.dart';
import 'support.dart';
import 'support_service.dart';
import 'support_updates.dart';

void main() {
  late ServiceDouble server;
  late NexioSession session;
  const data = {'id': 'n1', 'title': '公告标题', 'content': '公告正文'};
  setUp(() {
    server = ServiceDouble()..reply = (_) => data;
    session = server.open();
  });
  tearDown(() => session.close());

  test(
    'public notices require consent but never a device id, empty and failed notices are skipped',
    () async {
      server.prefs.remove('consentVersion');
      expect(await Notice.fetch(session), isNull);
      expect(server.requests, isEmpty);
      server.prefs['consentVersion'] = NexioSession.policyVersion;
      final n = await Notice.fetch(session);
      expect(n?.title, '公告标题');
      expect(n?.content, '公告正文');
      final req = server.requests.single;
      expect(req.url, api('notice'));
      expect(req.method, 'GET');
      expect(req.body, isEmpty);
      expect(server.device.reads, 0);
      server.reply = (_) => const {
        'id': 101,
        'title': '公告 \u00b7 提醒',
        'content': '第一行\n第二行\u2022内容',
      };
      final numeric = await Notice.fetch(session);
      expect(numeric?.id, '101');
      expect(numeric?.title, '公告 提醒');
      expect(numeric?.content, '第一行\n第二行 内容');
      for (final item in [null, '', '  ', false, []]) {
        server.reply = (_) => {...data, 'id': item};
        expect(await Notice.fetch(session), isNull);
      }
      server.reply = (_) => throw const SocketException('offline');
      expect(await Notice.fetch(session), isNull);
    },
  );

  late AppModel m;
  late BuildContext context;
  Future<void> open(WidgetTester t) async {
    setup(t, const Size(326, 585));
    m = fixture();
    addTearDown(m.dispose);
    final key = GlobalKey();
    await show(t, m, Scaffold(key: key), scale: 1.45);
    context = key.currentContext!;
  }

  testWidgets(
    'backdrop tap hides for one launch, Done marks the id and a new id is shown',
    (t) async {
      await open(t);
      final prompt = NoticePrompt();
      prompt.resume(context, session);
      await t.pumpAndSettle();
      expect(find.text('公告标题'), findsOneWidget);
      await t.tapAt(const Offset(20, 30));
      await t.pumpAndSettle();
      expect(m.prefs.containsKey('seenNotice'), isFalse);
      await prompt.resume(context, session);
      expect(server.requests, hasLength(1));
      final second = NoticePrompt();
      second.resume(context, session);
      await t.pumpAndSettle();
      await t.tap(find.text('完成'));
      await t.pumpAndSettle();
      expect(m.prefs['seenNotice'], 'n1');
      NoticePrompt().resume(context, session);
      await t.pumpAndSettle();
      expect(find.text('完成'), findsNothing);
      server.reply = (_) => {...data, 'id': 'n2'};
      NoticePrompt().resume(context, session);
      await t.pumpAndSettle();
      expect(find.text('公告正文'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'pause defers a pending announcement and revocation discards its response',
    (t) async {
      await open(t);
      final prompt = NoticePrompt();
      var pending = Completer<Object>();
      server.reply = (_) => pending.future;
      final request = prompt.resume(context, session);
      prompt.pause();
      pending.complete(data);
      await request;
      await t.pumpAndSettle();
      expect(find.text('完成'), findsNothing);
      expect(prompt.pending, isTrue);
      prompt.resume(context, session);
      await t.pumpAndSettle();
      expect(find.text('完成'), findsOneWidget);
      expect(server.requests, hasLength(1));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      pending = Completer<Object>();
      final lateReply = NoticePrompt().resume(context, session);
      session.close();
      pending.complete(data);
      await lateReply;
      await t.pumpAndSettle();
      expect(find.text('完成'), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'release reminder waits for the announcement to finish closing and never loops after dismissal',
    (t) async {
      await open(t);
      final u = UpdateFixture();
      final updates = u.open();
      addTearDown(updates.dispose);
      addTearDown(u.session.close);
      final gate = NoticePrompt().resume(context, session);
      final reminder = UpdateReminder();
      reminder.resume(context, updates, after: gate);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 3));
      expect(find.text('完成'), findsOneWidget);
      expect(find.text('前往更新'), findsNothing);
      await t.tap(find.text('完成'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 160));
      expect(find.text('前往更新'), findsNothing);
      await t.pumpAndSettle();
      expect(find.text('前往更新'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      reminder.resume(context, updates);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text('前往更新'), findsNothing);
      await close(t);
    },
  );
}
