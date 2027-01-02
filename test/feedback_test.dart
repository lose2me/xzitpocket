import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:xzitpocket/data/feedback.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/ui/feedback/contact.dart';
import 'package:xzitpocket/ui/feedback/form.dart';
import 'package:xzitpocket/ui/feedback/history.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'support.dart';
import 'support_service.dart';

Json record(
  String name,
  String status, {
  String type = 'bug',
  String at = '2026-12-22T12:00:00Z',
}) => {
  'id': 'id-$name',
  'type': type,
  'title': name,
  'status': status,
  'created_at': at,
  'updated_at': at,
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  late ServiceDouble api;
  late FeedbackClient client;
  setUp(() {
    api = ServiceDouble();
    client = FeedbackClient(api.open());
  });
  tearDown(() => client.session.close());

  Future<String> submit({
    String title = ' hi ',
    String email = ' ',
    String content = ' details ',
  }) => client.submit(
    kind: FeedbackKind.feature,
    title: title,
    content: content,
    email: email,
    locale: 'zh-TW',
  );

  test(
    'validate locally before reading identity, trim and send only published fields',
    () async {
      for (final f in [
        submit(content: ' 1234  '),
        submit(email: 'a@b'),
        submit(title: 'a' * 81),
        submit(content: 'a' * 2001),
        submit(email: 'a' * 120 + '@e.org'),
      ]) {
        await expectLater(f, throwsFormatException);
      }
      expect(api.device.reads, 0);
      expect(api.requests, isEmpty);
      api.reply = (_) => {'id': 'demo'};
      expect(await submit(), 'demo');
      final req = api.requests.single;
      expect(req.url.path, '/api/feedback');
      expect(req.method, 'POST');
      expect(req.body, {
        'type': 'feature',
        'title': 'hi',
        'email': '',
        'content': 'details',
        'locale': 'zh-TW',
        'device_id': 'app-specific',
        'app_version': '3.0.0',
        'platform': 'android',
        'os_version': '17',
        'device_model': 'model',
      });
      api.reply = (_) => {'ok': false, 'error': 'no'};
      await expectLater(submit(), throwsFormatException);
      client.session.close();
      await expectLater(submit(), throwsFormatException);
      await expectLater(client.roadmap(), throwsFormatException);
      expect(api.requests, hasLength(2));
    },
  );

  test(
    'personal history scopes by device and never deletes a published item',
    () async {
      api.reply = (_) => {
        'records': [record('one', 'pending'), record('two', 'received')],
      };
      final history = await client.mine(email: ' a+b@example.test ');
      expect(api.requests.single.url.queryParameters, {
        'device_id': 'app-specific',
        'email': 'a+b@example.test',
        'limit': '100',
      });
      await expectLater(
        client.delete(history.items.last),
        throwsFormatException,
      );
      expect(api.requests, hasLength(1));
      api.reply = (_) => {'ok': true};
      await client.delete(history.items.first);
      expect(api.requests.last.url.path, '/api/feedback/delete');
      expect(api.requests.last.body, {
        'id': 'id-one',
        'device_id': 'app-specific',
      });
      api.reply = (_) => {'ok': false};
      await expectLater(
        client.delete(history.items.first),
        throwsFormatException,
      );
      await expectLater(client.mine(), throwsFormatException);
      expect(
        api.requests.last.url.queryParameters.containsKey('email'),
        isFalse,
      );
    },
  );

  test(
    'roadmap keeps the server offset, sorts releases first and sends no identity',
    () async {
      api.reply = (_) => {
        'has_more': true,
        'records': [
          record('closed', 'rejected'),
          record('new', 'received'),
          record('older', 'planned', at: '2025-07-01T04:00:00Z'),
          record('live', 'released'),
          record('soon', 'pending_release'),
        ],
      };
      final page = await client.roadmap(kind: FeedbackKind.bug, offset: 10);
      expect(page.more, isTrue);
      expect(api.requests.single.url.queryParameters, {
        'offset': '10',
        'limit': '10',
        'type': 'bug',
      });
      expect(api.device.reads, 0);
      page.items.sort(FeedbackItem.compare);
      expect(page.items.map((e) => e.title), [
        'soon',
        'new',
        'older',
        'live',
        'closed',
      ]);
      expect(
        [
          'pending',
          'reviewing',
          'planned',
          'in_progress',
          'done',
          'pending_release',
          'released',
          'duplicate',
          'rejected',
        ].map(FeedbackItem.stage),
        [0, 0, 1, 2, 3, 3, 4, -1, -1],
      );
      api.reply = (_) => {'has_more': true, 'records': []};
      expect((await client.roadmap()).more, isFalse);
    },
  );

  Future<void> display(
    WidgetTester t,
    Widget page, {
    Size size = const Size(390, 844),
    int language = 0,
    double scale = 1,
  }) async {
    setup(t, size);
    final m = fixture(language: language, dark: language > 0);
    addTearDown(m.dispose);
    await show(t, m, page, scale: scale);
    await t.pumpAndSettle();
  }

  testWidgets(
    'form preserves emoji, blocks double sends and resets after success',
    (t) async {
      final pending = Completer<Json>();
      api.reply = (_) => pending.future;
      await display(t, FeedbackForm(client: client));
      final fields = find.byType(TextField);
      expect(t.widget<NexioButton>(find.byType(NexioButton)).onPressed, isNull);
      await t.tap(find.text('功能建议'));
      await t.pumpAndSettle();
      await t.enterText(fields.first, 'a' * 78 + '😊abc');
      expect(
        t.widget<TextField>(fields.first).controller!.text,
        'a' * 78 + '😊',
      );
      await t.enterText(fields.first, 'a' * 79 + '😊');
      expect(t.widget<TextField>(fields.first).controller!.text, 'a' * 79);
      await t.enterText(fields.at(1), '测试能正常使用');
      await t.enterText(fields.last, 'a@b');
      await t.pump();
      await t.tap(find.text('提交'));
      await t.pump();
      expect(api.requests, isEmpty);
      await t.enterText(fields.last, 'a@b.test');
      await t.pump();
      final send = t.widget<NexioButton>(find.byType(NexioButton)).onPressed!;
      send();
      send();
      await t.pump();
      expect(api.requests.single.body['type'], 'feature');
      expect(api.requests.single.body['locale'], 'zh-CN');
      expect(find.text('提交中…'), findsOneWidget);
      pending.complete({'id': '42'});
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      RawLottie check() => t.widget<RawLottie>(find.byType(RawLottie));
      final clip = check().composition!;
      expect(clip.durationFrames.round(), 121);
      expect(clip.frameRate, 60);
      expect(clip.images, isEmpty);
      expect(clip.fonts, isEmpty);
      expect(check().progress, inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(check().progress, 1);
      expect(find.text('单号 42'), findsOneWidget);
      await t.tap(find.text('再写一条'));
      await t.pumpAndSettle();
      expect(
        t
            .widgetList<TextField>(fields)
            .every((w) => w.controller!.text.isEmpty),
        isTrue,
      );
      await close(t);
    },
  );

  testWidgets(
    'empty search history opens the composer without sending a request',
    (t) async {
      api.reply = (_) => {'records': []};
      var opened = false;
      await display(
        t,
        FeedbackHistory(
          client: client,
          embedded: true,
          onWrite: () => opened = true,
        ),
      );
      await t.tap(find.text('写反馈'));
      await t.pumpAndSettle();
      expect(opened, isTrue);
      expect(api.requests.single.method, 'GET');
      await close(t);
    },
  );

  testWidgets(
    'history shows replies, supports cancellation and removes only after server success',
    (t) async {
      api.reply = (r) => r.method == 'GET'
          ? {
              'records': [
                {
                  ...record('one', 'pending'),
                  'content': 'details',
                  'timeline': [
                    {'note': 'step', 'status': 'received'},
                  ],
                },
                {...record('two', 'duplicate'), 'status_note': 'answer'},
              ],
            }
          : {'ok': true};
      await display(t, FeedbackHistory(client: client));
      expect(find.text('已结束 重复提交'), findsOneWidget);
      expect(find.text('官方回复'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
      await t.tap(find.text('details'));
      await t.pumpAndSettle();
      expect(find.text('step'), findsOneWidget);
      for (final choice in ['取消', '删除']) {
        await t.tap(find.text('删除'));
        await t.pumpAndSettle();
        expect(find.text('删除这条反馈？'), findsOneWidget);
        await t.tap(find.text(choice).last);
        await t.pumpAndSettle();
        if (choice == '取消') expect(api.requests, hasLength(1));
      }
      expect(api.requests, hasLength(2));
      expect(find.text('one'), findsNothing);
      expect(find.text('two'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'rapid roadmap filters ignore stale requests and retry a failed page without losing data',
    (t) async {
      final late = Completer<Json>();
      var calls = 0;
      api.reply = (r) {
        final q = r.url.queryParameters;
        if (q['type'] == null) return late.future;
        if (q['type'] == 'feature') return {'records': []};
        if (q['offset'] == '0') {
          return {
            'records': [record('released', 'released')],
            'has_more': true,
          };
        }
        if (calls++ == 0) throw NetworkStatus(503);
        return {
          'records': [
            record('first', 'pending_release'),
            record('fix', 'in_progress'),
          ],
        };
      };
      await display(
        t,
        FeedbackHistory(client: client, roadmap: true),
        size: const Size(1150, 870),
      );
      await t.tap(find.text('新功能'));
      await t.pumpAndSettle();
      expect(find.text('没有符合筛选的条目'), findsOneWidget);
      await t.tap(find.text('Bug 修复'));
      await t.pumpAndSettle();
      expect(find.text('released'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      await t.tap(find.text('重试'));
      await t.pumpAndSettle();
      late.complete({
        'records': [record('old', 'done')],
      });
      await t.pumpAndSettle();
      expect(find.text('old'), findsNothing);
      expect(find.text('修复中'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('first')).dy,
        lessThan(t.getTopLeft(find.text('released')).dy),
      );
      expect(api.requests.map((r) => r.url.queryParameters['offset']), [
        '0',
        '0',
        '0',
        '1',
        '1',
      ]);
      await close(t);
    },
  );

  testWidgets(
    'narrow and enlarged English screens retain all navigation and retry affordances',
    (t) async {
      api.reply = (_) => throw NetworkStatus(502);
      for (final page in [
        const ContactPage(),
        FeedbackForm(client: client),
        FeedbackHistory(client: client, roadmap: true),
      ]) {
        await display(
          t,
          page,
          size: const Size(320, 606),
          language: 4,
          scale: 1.4,
        );
        if (page is FeedbackHistory) expect(find.text('Retry'), findsOneWidget);
        expect(t.takeException(), isNull);
        await close(t);
      }
    },
  );

  testWidgets('settings search opens the feedback form in the tablet pane', (
    t,
  ) async {
    await display(t, const SettingsPage(), size: const Size(1194, 834));
    await t.enterText(find.byType(TextField).first, '应用内反馈');
    await t.pumpAndSettle();
    await t.tap(find.text('问题反馈/反馈与建议/应用内反馈'));
    await t.pumpAndSettle();
    final form = find.byType(FeedbackForm);
    expect(form, findsOneWidget);
    expect(t.getTopLeft(form).dx, greaterThan(400));
    expect(find.byType(ContactPage), findsNothing);
    expect(find.text('提交'), findsOneWidget);
    await close(t);
  });
}
