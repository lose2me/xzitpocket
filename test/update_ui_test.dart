import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/updates/controller.dart';
import 'package:xzitpocket/data/updates/history.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/updates/history.dart';
import 'package:xzitpocket/ui/updates/action.dart';
import 'package:xzitpocket/ui/updates/preferences.dart';
import 'package:xzitpocket/ui/updates/reminder.dart';
import 'package:xzitpocket/ui/updates/updates.dart';
import 'support.dart';
import 'support_updates.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
    await ReleaseHistory.entries;
  });
  late UpdateFixture f;
  late UpdateController ctrl;
  setUp(() {
    f = UpdateFixture();
    ctrl = f.open();
  });
  tearDown(() {
    ctrl.dispose();
    f.session.close();
  });

  test(
    'all 49 pinned releases keep 550 localized notes without dot separators',
    () async {
      final entries = await ReleaseHistory.entries;
      expect(entries, hasLength(49));
      expect(entries.first.tag, 'v2.0.7-1225');
      expect(entries.first.date, '2026-12-25');
      expect(entries.last.tag, 'v0.0.4-0616');
      expect(entries.fold<int>(0, (s, r) => s + r.count), 550);
      for (final i in [0, 1, 2, 3, 4]) {
        final notes = entries.expand((r) => r.changes(i));
        expect(
          notes.every(
            (line) =>
                line.isNotEmpty &&
                !line.runes.any(const {183, 8226, 8231, 8901, 12539}.contains),
          ),
          isTrue,
        );
      }
    },
  );

  for (final scale in [1.0, 1.6]) {
    testWidgets('change notes align at 22sp and fold on a body tap at $scale', (
      t,
    ) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const ChangeHistoryPage(), scale: scale);
      await t.pumpAndSettle();
      final entry = ReleaseHistory.loaded!.first;
      final first = find.text(entry.changes(0).first);
      final title = find.text(entry.tag);
      expect(
        t.getTopLeft(first).dx - t.getTopLeft(title).dx,
        closeTo(8 * scale - 2, .1),
      );
      final line = 22 * scale;
      final height = t.getSize(first).height;
      expect(height, closeTo((height / line).round() * line, 1));
      await t.tap(first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final arrow = t.widget<AnimatedRotation>(
        find.byType(AnimatedRotation).first,
      );
      expect(arrow.turns, -.25);
      expect(arrow.duration, const Duration(milliseconds: 200));
      expect(arrow.curve, Curves.fastOutSlowIn);
      await t.pumpAndSettle();
      expect(first, findsNothing);
      await t.tap(title);
      await t.pumpAndSettle();
      expect(first, findsOneWidget);
      await close(t);
    });
  }

  testWidgets('history flip starts at the card in the local settings pane', (
    t,
  ) async {
    setup(t, const Size(1120, 780));
    final m = fixture();
    addTearDown(m.dispose);
    await show(
      t,
      m,
      Row(
        children: [
          const SizedBox(width: 420),
          Expanded(
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => UpdatesPage(ctrl, embedded: true),
              ),
            ),
          ),
        ],
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('更新日志'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 160));
    final flip = t.widget<NexioFlipTransition>(
      find.byType(NexioFlipTransition),
    );
    expect(flip.anchor.center.dx, closeTo(350, 1));
    expect(flip.anchor.left, greaterThan(0));
    expect(flip.anchor.right, lessThan(700));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byType(ChangeHistoryPage)).dx, closeTo(420, .5));
    await close(t);
  });

  testWidgets(
    'flip the version card, collapse the latest changes and return without losing the update state',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, UpdatesPage(ctrl));
      await t.pumpAndSettle();
      expect(find.text('发现新版本'), findsOneWidget);
      expect(t.getSize(find.byType(UpdateAction)).height, closeTo(52, 1));
      expect(find.text('更新日志').hitTestable(), findsOneWidget);
      expect(find.text('v3.0.0'), findsOneWidget);
      expect(find.text('v3.0.1-1225'), findsOneWidget);
      await t.tap(find.text('更新日志'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 220));
      expect(find.byType(NexioFlipTransition), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.byType(ChangeHistoryPage), findsOneWidget);
      final note = ReleaseHistory.loaded!.first.changes(0).first;
      expect(find.text(note), findsOneWidget);
      await t.tap(find.text('v2.0.7-1225'));
      await t.pumpAndSettle();
      expect(find.text(note), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('v3.0.1-1225'), findsOneWidget);
      expect(f.server.requests, hasLength(1));
      await close(t);
    },
  );

  testWidgets(
    'preferences can change the channel under the cached page and stop automatic checking',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, UpdatesPage(ctrl));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('更多').last);
      await t.pumpAndSettle();
      await t.tap(find.text('更新设置'));
      await t.pumpAndSettle();
      expect(find.byType(UpdatePreferences), findsOneWidget);
      await t.tap(find.text('自动检查更新'));
      await t.pumpAndSettle();
      expect(ctrl.automatic, isFalse);
      await t.tap(find.text('更新通道'));
      await t.pumpAndSettle();
      await t.tap(find.text('Beta'));
      await t.pumpAndSettle();
      expect(ctrl.beta, isTrue);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(ctrl.stage, UpdateStage.idle);
      await t.tap(find.text('检查更新'));
      await t.pumpAndSettle();
      expect(ctrl.stage, UpdateStage.available);
      await close(t);
    },
  );

  testWidgets(
    'a reminder waits for visibility, respects pause and ignores only one tag',
    (t) async {
      setup(t, const Size(320, 610));
      final m = fixture();
      addTearDown(m.dispose);
      final reminder = UpdateReminder();
      final key = GlobalKey();
      await show(t, m, Scaffold(key: key, body: const SizedBox()));
      void resume() => reminder.resume(key.currentContext!, ctrl);
      resume();
      await t.pump(const Duration(milliseconds: 2000));
      expect(find.text('前往更新'), findsNothing);
      reminder.pause();
      await t.pump(const Duration(seconds: 3));
      expect(find.text('前往更新'), findsNothing);
      resume();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await t.tap(find.text('忽略本次'));
      await t.pumpAndSettle();
      expect(ctrl.needsPrompt, isFalse);
      resume();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text('前往更新'), findsNothing);
      f.now = f.now.add(const Duration(days: 1));
      f.server.reply = (_) => [release('v3.0.2')];
      resume();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await t.tap(find.text('前往更新'));
      await t.pumpAndSettle();
      expect(find.byType(UpdatesPage), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'a compact large-text layout can open and rotate the history, in English',
    (t) async {
      setup(t, const Size(294, 520));
      final m = fixture(language: 4, dark: true);
      addTearDown(m.dispose);
      f.server.reply = (_) => throw const SocketException('offline');
      await show(t, m, UpdatesPage(ctrl), scale: 1.65);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Changelog'));
      await t.pumpAndSettle();
      await t.drag(find.byType(CustomScrollView), const Offset(0, -196));
      await t.pumpAndSettle();
      await t.tap(find.text('Changelog'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 125));
      t.view.physicalSize = const Size(1060, 800);
      await t.pumpAndSettle();
      expect(find.text('v2.0.7-1225'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await close(t);
    },
  );
}
