import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/reminder_access.dart';
import 'package:xzitpocket/ui/reminder_focus.dart';
import 'package:xzitpocket/ui/reminders.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  testWidgets('Android counts only permissions with an actual system status', (
    t,
  ) async {
    setup(t, const Size(360, 788));
    final m = fixture();
    addTearDown(m.dispose);
    final opened = <String>[];
    Future<void> render(int api, {bool granted = false}) async {
      await show(
        t,
        m,
        Scaffold(
          body: ReminderChecklist(
            status: {
              'androidApi': api,
              'promotion': true,
              'precise': granted,
              'battery': granted,
              'dnd': granted,
            },
            open: opened.add,
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    await render(37);
    expect(find.text('3 项待授权'), findsOneWidget);
    expect(find.text('未关闭'), findsOneWidget);
    expect(find.text('未授权'), findsNWidgets(2));
    expect(
      t.widget<Text>(find.text('已授权')).style!.color,
      const Color(0xff4caf50),
    );
    for (final key in ['实况通知权限', '精确闹钟权限', '电池优化', '勿扰权限', '自启动权限']) {
      await t.tap(find.text(key));
      await t.pumpAndSettle();
    }
    expect(opened, ['promotion', 'precise', 'battery', 'dnd', 'autostart']);
    await render(37, granted: true);
    expect(find.text('全部已就绪'), findsOneWidget);
    expect(find.text('前往检查'), findsOneWidget);
    await render(28);
    expect(find.text('1 项待授权'), findsOneWidget);
    for (final key in ['实况通知权限', '精确闹钟权限', '勿扰权限']) {
      expect(find.text(key), findsNothing);
    }
    await close(t);
  });

  testWidgets(
    'class focus can request access again and retains the chosen mode',
    (t) async {
      setup(t, const Size(360, 788));
      final m = fixture()..updateReminders({'enabled': true});
      addTearDown(m.dispose);
      var requests = 0;
      Future<void> render(bool granted) async {
        await show(
          t,
          m,
          Scaffold(
            body: Center(
              child: ReminderFocus(granted: granted, request: () => requests++),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> tap(String title) async {
        await t.tap(find.text(title).last);
        await t.pumpAndSettle();
      }

      await render(false);
      expect(find.text('勿扰模式档位'), findsNothing);
      await tap('自动开启勿扰');
      expect(requests, 1);
      expect(find.text('静音模式 (SILENT)'), findsOneWidget);
      expect(find.text('未授予勿扰权限'), findsOneWidget);
      await tap('去授权');
      expect(requests, 2);
      await render(true);
      expect(find.text('去授权'), findsNothing);
      await tap('勿扰模式档位');
      for (final text in ['屏蔽全部通知与铃声', '关闭铃声与振动', '只放行优先通知']) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.text('仅闹钟'), findsNothing);
      await tap('只放行优先通知');
      expect(m.reminderSettings['focusMode'], 0);
      await tap('自动开启勿扰');
      expect(find.text('勿扰模式档位'), findsNothing);
      await tap('自动开启勿扰');
      expect(find.text('勿扰模式 (PRIORITY)'), findsOneWidget);
      expect(requests, 2);
      m.updateReminders({'focusMode': 1});
      await t.pumpAndSettle();
      expect(find.text('仅闹钟'), findsOneWidget);
      await tap('勿扰模式档位');
      await tap('完全勿扰 (DND)');
      expect(m.reminderSettings['focusMode'], 2);
      await close(t);
    },
  );

  for (final width in [390.0, 1024.0]) {
    testWidgets(
      'the notification panel opens from the tapped row and returns at $width',
      (t) async {
        setup(t, Size(width, 860));
        final m = fixture();
        addTearDown(m.dispose);
        await show(t, m, const RemindersPage());
        await t.pumpAndSettle();
        final row = find.ancestor(
          of: find.text('通知外观'),
          matching: find.byType(NexioTile),
        );
        final source = t.getRect(row);
        final motion = find.byType(NexioMorphTransition);
        await t.tap(row);
        await t.pump();
        await t.pump(const Duration(milliseconds: 75));
        final morph = t.widget<NexioMorphTransition>(motion);
        expect(morph.anchor, source);
        expect(morph.sourceRadius, 20);
        expect(morph.targetRadius, 34);
        expect(morph.animation.value, inExclusiveRange(0, .5));
        // On a phone both surfaces can have the same width and center.
        // The animated clip, rather than the destination layout box, moves.
        final surface = t.renderObject<RenderBox>(motion);
        int visibleHeight() => [
          for (var i = -100; i < surface.size.height + 100; i++)
            if (surface.hitTest(
              BoxHitTestResult(),
              position: Offset(surface.size.width / 2, i.toDouble()),
            ))
              i,
        ].length;
        final opening = visibleHeight();
        await t.pumpAndSettle();
        final open = visibleHeight();
        expect(opening, inExclusiveRange(source.height, open));
        expect(find.text('精简范围'), findsOneWidget);
        expect(t.binding.transientCallbackCount, 0);
        await t.binding.handlePopRoute();
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(visibleHeight(), inExclusiveRange(source.height, open));
        expect(morph.animation.status, AnimationStatus.reverse);
        await t.pumpAndSettle();
        expect(motion, findsNothing);
        expect(t.getRect(row), source);
        await close(t);
      },
    );
  }
}
