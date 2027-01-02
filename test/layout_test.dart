import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/onboarding.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/actions.dart';
import 'package:xzitpocket/ui/ai.dart';
import 'package:xzitpocket/ui/mcp.dart';
import 'package:xzitpocket/ui/transfer.dart';
import 'package:xzitpocket/ui/backup.dart';
import 'package:xzitpocket/ui/reminders.dart';
import 'package:xzitpocket/ui/widgets.dart';
import 'package:xzitpocket/ui/holidays.dart';
import 'package:xzitpocket/ui/routines.dart';
import 'package:xzitpocket/ui/appearance.dart';
import 'package:xzitpocket/ui/catalog.dart';
import 'package:xzitpocket/ui/caldav.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  for (final size in const [
    Size(320, 568),
    Size(360, 780),
    Size(412, 915),
    Size(600, 960),
    Size(768, 1024),
    Size(844, 390),
    Size(1024, 768),
    Size(1280, 800),
    Size(1440, 1024),
  ]) {
    testWidgets(
      'home, timeline, day, dark settings ${size.width}x${size.height}',
      (tester) async {
        setup(tester, size);
        final m = fixture(dark: size.width >= 600);
        await show(tester, m, const Home());
        expect(find.text('第1周'), findsWidgets);
        m.style['timeline'] = true;
        m.changed();
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('今日').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('期中考试'), findsWidgets);
        await show(tester, m, const SettingsPage());
        expect(find.text('设置'), findsWidgets);
        await close(tester);
        m.dispose();
      },
    );
  }
  final screens = <String, Widget>{
    'Home': const Home(),
    'Settings': const SettingsPage(),
    'CourseSettings': const ScheduleSettings(),
    'Catalog': const CatalogPage(),
    'Courses': const CourseManager(),
    'Appearance': const AppearancePage(week: 1),
    'Preferences': const Preferences(),
    'Holidays': const HolidaysPage(),
    'Routines': const RoutinesPage(),
    'Backup': const BackupPage(),
    'Reminders': const RemindersPage(),
    'Widgets': const WidgetsPage(),
    'Import': const TransferPage(),
    'Editor': EntryEditor(slot: Slot(monday.date)),
    'Agenda': EntryEditor(slot: Slot(monday.date), kind: EntryKind.agenda),
    'About': const AboutPage(),
    'AI': const AiPage(),
    'CalDAV': const CalDavPage(),
    'MCP': const McpPage(),
  };
  for (final e in screens.entries) {
    testWidgets('${e.key} narrow split-screen and large system text', (
      tester,
    ) async {
      setup(tester, const Size(320, 590));
      final m = fixture(language: 4);
      await show(tester, m, e.value, scale: 1.45);
      if (e.key == 'Widgets') {
        expect(
          find.byKey(const ValueKey('widget-gallery')).hitTestable(),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Other Actions').hitTestable());
        await tester.pumpAndSettle();
        final scrollable = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Hide finished classes'),
          180,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
      }
      if (['Reminders', 'Backup', 'Widgets'].contains(e.key)) {
        expect(
          find.byType(NexioTile).hitTestable().evaluate().isNotEmpty,
          true,
        );
        for (final b in find.byType(NexioButton).evaluate()) {
          expect(b.size!.height, lessThan(155));
        }
      }
      final scroll = find.byType(Scrollable).hitTestable();
      if (scroll.evaluate().isNotEmpty && e.key != 'Home') {
        await tester.drag(scroll.first, const Offset(0, -550));
        await tester.pumpAndSettle();
      }
      await close(tester);
      m.dispose();
    });
  }
  testWidgets(
    'English interface keeps course data and system strings separate',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture(language: 4);
      m.library.folders = ['Test folder'];
      m.schedule
        ..folder = 'Test folder'
        ..name = 'Test schedule'
        ..courses.clear();
      m.schedule.routine.data['name'] = 'Default';
      m.library.agenda.clear();
      final unexpected = <String, Set<String>>{};
      for (final entry in screens.entries) {
        await show(t, m, entry.value);
        for (int i = 0; i < 7; i++) {
          for (final label in t.widgetList<Text>(find.byType(Text))) {
            final value = label.data ?? label.textSpan?.toPlainText() ?? '';
            if (RegExp(r'[\u3400-\u9fff]').hasMatch(value)) {
              (unexpected[entry.key] ??= <String>{}).add(value);
            }
          }
          if (entry.key == 'Home') break;
          final scroll = find.byType(Scrollable).hitTestable();
          if (scroll.evaluate().isEmpty) break;
          await t.drag(scroll.first, const Offset(0, -440));
          await t.pumpAndSettle();
        }
        await close(t);
      }
      expect(unexpected, isEmpty);
      m.dispose();
    },
  );
  testWidgets('resizing keeps the selected week, including a vertical hinge', (
    tester,
  ) async {
    setup(tester, const Size(390, 844));
    final m = fixture();
    await show(tester, m, const Home());
    await tester.drag(weekPages.first, const Offset(-330, 0));
    await tester.pumpAndSettle();
    expect(find.text('第2周'), findsOneWidget);
    for (final size in const [
      Size(1300, 790),
      Size(910, 730),
      Size(390, 844),
    ]) {
      tester.view.physicalSize = size;
      await show(
        tester,
        m,
        const Home(),
        features: size.width != 910
            ? []
            : const [
                DisplayFeature(
                  bounds: Rect.fromLTWH(415, 0, 28, 730),
                  type: DisplayFeatureType.hinge,
                  state: DisplayFeatureState.postureFlat,
                ),
              ],
      );
      await tester.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      expect(weekPages, findsOneWidget);
      expect(
        tester
            .state<ScrollableState>(
              find
                  .descendant(of: weekPages, matching: find.byType(Scrollable))
                  .first,
            )
            .position
            .pixels,
        greaterThan(0),
      );
    }
    await close(tester);
    m.dispose();
  });
  testWidgets(
    'boot welcome persists the chosen language, consent is required',
    (tester) async {
      setup(tester, const Size(360, 780));
      final m = fixture()..prefs['onboarded'] = false;
      await tester.pumpWidget(NexioApp(model: m));
      await tester.pump(const Duration(seconds: 2));
      await tester.tapAt(const Offset(180, 632));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('设置语言'), findsOneWidget);
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('协议与声明'), findsOneWidget);
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(m.onboarded, isFalse);
      await tester.tap(find.textContaining('我已阅读'));
      await tester.pump();
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('基础设置'), findsOneWidget);
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('开始使用'));
      await tester.pump();
      final home = find.byType(Home);
      final homeState = tester.state(home);
      double scale() => tester
          .widget<Transform>(
            find.ancestor(of: home, matching: find.byType(Transform)).first,
          )
          .transform
          .storage[0];
      expect(scale(), closeTo(1.36, .0001));
      expect(find.byType(Welcome), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(scale(), lessThan(1));
      await tester.pump(const Duration(milliseconds: 110));
      expect(find.byType(Welcome), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      expect(scale(), 1);
      expect(tester.state(home), same(homeState));
      expect(m.onboarded, isTrue);
      await close(tester);
      m.dispose();
    },
  );
}
