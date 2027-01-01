import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/about/privacy.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'support.dart';
import 'support_service.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  AppModel model() {
    final m = AppModel(
      device: ProfileDevice(),
      persistent: false,
      preferences: {
        'language': 0,
        'onboarded': true,
        'weather': false,
        'consentVersion': NexioSession.policyVersion,
      },
    );
    addTearDown(m.dispose);
    return m;
  }

  testWidgets(
    'the logo stops animating under the collapsed header and resumes at the top',
    (t) async {
      setup(t, const Size(360, 780));
      final m = model();
      await show(t, m, const AboutPage());
      await t.pump();
      expect(find.text('v3.0.0'), findsOneWidget);
      expect(find.text('关于应用'), findsNothing);
      final clock = t
          .widget<NexioFlowBackground>(find.byType(NexioFlowBackground))
          .seconds;
      final title = find.byType(NexioFlowInk);
      expect(t.widget<NexioFlowInk>(title).background.seconds, same(clock));
      final at = clock.value;
      await t.pump(const Duration(milliseconds: 100));
      expect(clock.value, greaterThan(at));
      final scroll = t
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      scroll.jumpTo(342);
      await t.pumpAndSettle();
      expect(find.text('关于应用'), findsOneWidget);
      expect(find.text('SoftGlass'), findsOneWidget);
      expect(title, findsNothing);
      final hidden = clock.value;
      await t.pump(const Duration(seconds: 3));
      expect(clock.value, hidden);
      await t.tap(find.text('特别致谢'));
      await finishDaySwipe(t);
      expect(find.text('SoftGlass'), findsNothing);
      scroll.jumpTo(0);
      await finishDaySwipe(t);
      expect(clock.value, greaterThan(hidden));
      expect(t.widget<NexioFlowInk>(title).background.seconds, same(clock));
      await t.tap(find.text('项目仓库'));
      await finishDaySwipe(t);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('Gitee'), findsOneWidget);
      final covered = clock.value;
      await t.pump(const Duration(seconds: 2));
      expect(clock.value, covered);
      await t.tap(find.text('完成'));
      await finishDaySwipe(t);
      expect(clock.value, greaterThan(covered));
      await close(t);
    },
  );

  testWidgets('solid mode keeps the title readable without a shader', (
    t,
  ) async {
    setup(t, const Size(320, 720));
    final m = model()..prefs['material'] = GlassMaterial.solid.index;
    await show(t, m, const AboutPage(), scale: 1.7);
    await t.pump(const Duration(milliseconds: 250));
    expect(find.text('Nexio Schedule'), findsOneWidget);
    expect(find.byType(NexioFlowInk), findsNothing);
    await close(t);
  });

  testWidgets(
    'policy and revoke are separate targets, cancellation leaves the session open',
    (t) async {
      setup(t, const Size(360, 780));
      final m = model();
      final session = m.session;
      final library = m.library;
      await show(t, m, const AboutPage());
      await t.tap(find.text('隐私政策'));
      await finishDaySwipe(t);
      expect(find.byType(PrivacyPage), findsOneWidget);
      expect(session.active, isTrue);
      await t.binding.handlePopRoute();
      await finishDaySwipe(t);
      await t.tap(find.text('撤回同意'));
      await finishDaySwipe(t);
      expect(find.byType(PrivacyPage), findsNothing);
      expect(find.text('撤回隐私政策同意'), findsOneWidget);
      await t.tap(find.text('取消'));
      await finishDaySwipe(t);
      expect(session.active, isTrue);
      await t.tap(find.text('撤回同意'));
      await finishDaySwipe(t);
      await t.tap(find.text('撤回同意').last);
      await finishDaySwipe(t);
      expect(session.active, isFalse);
      expect(m.onboarded, isFalse);
      expect(m.library, same(library));
      await close(t);
    },
  );

  testWidgets(
    'selecting a language on a tablet and returning to system language',
    (t) async {
      setup(t, const Size(1180, 820));
      final m = model()..systemLanguage = 3;
      await show(t, m, const AboutPage(embedded: true));
      await t.tap(find.text('应用语言'));
      await finishDaySwipe(t);
      await t.tap(find.text('English'));
      await finishDaySwipe(t);
      expect(m.language, 4);
      await t.tap(find.text('应用语言'));
      await finishDaySwipe(t);
      await t.tap(find.text('跟随系统'));
      await finishDaySwipe(t);
      expect(m.language, 3);
      expect(m.prefs, isNot(contains('language')));
      await close(t);
    },
  );

  testWidgets('system locale changes update only users who follow the system', (
    t,
  ) async {
    setup(t, const Size(390, 810));
    final m = fixture()..prefs.remove('language');
    addTearDown(m.dispose);
    final platform = t.binding.platformDispatcher;
    addTearDown(platform.clearLocaleTestValue);
    platform.localeTestValue = const Locale('ja');
    await t.pumpWidget(NexioApp(model: m));
    await finishDaySwipe(t);
    expect(m.language, 3);
    platform.localeTestValue = const Locale('zh', 'HK');
    await finishDaySwipe(t);
    expect(m.language, 2);
    m.selectLanguage(0);
    platform.localeTestValue = const Locale('en');
    await finishDaySwipe(t);
    expect(m.language, 0);
    m.selectLanguage(-1);
    await finishDaySwipe(t);
    expect(m.language, 4);
    expect(
      t.widget<MaterialApp>(find.byType(MaterialApp)).locale,
      const Locale('en'),
    );
    await close(t);
  });
}
