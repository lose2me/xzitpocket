import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/onboarding.dart';
import 'package:xzitpocket/ui/welcome/backdrop.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  testWidgets(
    'back mid expansion resumes from the visible card, then opens again',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture()..prefs['onboarded'] = false;
      await t.pumpWidget(NexioApp(model: m));
      await t.pump(const Duration(seconds: 2));
      const button = Offset(180, 632);
      final card = find.byKey(const ValueKey('language-morph'));
      await t.tapAt(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 240));
      final early = t.getRect(card);
      expect(early.width, inExclusiveRange(96, 304));
      expect(early.center.dy, inExclusiveRange(322, 632));
      await t.binding.handlePopRoute();
      await t.pump();
      expect(t.getRect(card), early);
      await t.pump(const Duration(milliseconds: 45));
      expect(t.getRect(card).width, lessThan(early.width));
      await t.pump(const Duration(milliseconds: 560));
      expect(card, findsNothing);
      expect(find.byType(WelcomeBackdrop), findsOneWidget);
      await t.tapAt(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 1600));
      expect(find.text('简体中文'), findsOneWidget);
      await t.tap(find.text('English'));
      await t.pumpAndSettle();
      expect(m.prefs['language'], 4);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 660));
      expect(find.byType(WelcomeBackdrop), findsOneWidget);
      await t.tapAt(button);
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      expect(m.prefs['language'], 4);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('设置语言'), findsNothing);
      expect(m.onboarded, isFalse);
      await close(t);
      m.dispose();
    },
  );

  testWidgets(
    'small windows can scroll all languages and rotate without losing the choice',
    (t) async {
      setup(t, const Size(288, 454));
      final m = fixture()..prefs['onboarded'] = false;
      await show(t, m, const Welcome(), scale: 2.1);
      await t.pump(const Duration(seconds: 2));
      await t.tapAt(const Offset(144, 401));
      await t.pump();
      await t.pump(const Duration(milliseconds: 1550));
      await t.drag(find.byType(ListView), const Offset(0, -440));
      await t.pumpAndSettle();
      await t.tap(find.text('English'));
      await t.pump();
      expect(m.prefs['language'], 4);
      t.view.physicalSize = const Size(720, 320);
      await t.pumpAndSettle();
      expect(find.text('English').hitTestable(), findsOneWidget);
      await t.drag(find.byType(ListView), const Offset(0, 540));
      await t.pumpAndSettle();
      await t.tap(find.text('简体中文'));
      expect(m.prefs['language'], 0);
      expect(t.takeException(), isNull);
      await close(t);
      m.dispose();
    },
  );

  testWidgets('setup opens from the selected card and can reverse mid-flight', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final m = fixture()..prefs['onboarded'] = false;
    await t.pumpWidget(NexioApp(model: m));
    await t.pump(const Duration(seconds: 2));
    await t.tapAt(const Offset(195, 696));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    final title = find.text('设置语言');
    final early = t.getCenter(title).dy;
    await t.pumpAndSettle();
    expect(early - t.getCenter(title).dy, greaterThan(90));

    await t.tap(find.text('English'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(find.text('Set language'), findsOneWidget);
    expect(title, findsOneWidget);
    await t.pumpAndSettle();
    expect(title, findsNothing);
    final row = find.ancestor(
      of: find.text('English'),
      matching: find.byType(NexioCard),
    );
    final rect = t.getRect(row);
    final globe = t.element(find.byType(RawLottie));
    final morph = find.byKey(const ValueKey('setup-morph'));
    NexioMorphTransition reveal() => t.widget<NexioMorphTransition>(morph);
    await t.tap(find.text('Continue'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(reveal().anchor, rect);
    final openness = reveal().animation.value;
    expect(openness, inExclusiveRange(0, 1));
    await t.binding.handlePopRoute();
    await t.pump();
    expect(reveal().animation.value, openness);
    await t.pumpAndSettle();
    expect(morph, findsNothing);
    expect(t.element(find.byType(RawLottie)), same(globe));
    expect(m.prefs['language'], 4);
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(reveal().animation.value, 1);
    expect(find.text('English'), findsNothing);
    t.view.physicalSize = const Size(780, 420);
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(morph, findsNothing);
    expect(find.text('Set language'), findsOneWidget);
    expect(m.onboarded, isFalse);
    await close(t);
    m.dispose();
  });

  testWidgets('tablet pages keep the same width and require explicit consent', (
    t,
  ) async {
    setup(t, const Size(800, 1100));
    final m = fixture()..prefs['onboarded'] = false;
    await t.pumpWidget(NexioApp(model: m));
    await t.pump(const Duration(seconds: 2));
    await t.tapAt(const Offset(400, 952));
    await t.pumpAndSettle();
    final english = find.text('English');
    await t.tap(english);
    await t.pumpAndSettle();
    Rect card(Finder label) =>
        t.getRect(find.ancestor(of: label, matching: find.byType(NexioCard)));
    final language = card(english);
    expect(language.left, 100);
    expect(language.width, 600);
    Future<void> next() async {
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
    }

    await next();
    final link = find.text('Nexio Schedule Privacy Policy');
    expect(card(link).width, language.width);
    expect(card(link).left, language.left);
    expect(
      find.textContaining('We strictly follow applicable laws'),
      findsOneWidget,
    );
    await t.tap(link);
    await t.pumpAndSettle();
    expect(find.text('1. Introduction and scope'), findsOneWidget);
    expect(m.session.active, isFalse);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(m.session.active, isFalse);
    await next();
    expect(link, findsOneWidget);
    expect(m.onboarded, isFalse);
    final agreement = find.textContaining('I have read');
    await t.tap(agreement);
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(1100, 800);
    await t.pumpAndSettle();
    expect(card(link).width, 684);
    await next();
    expect(find.text('Basic settings'), findsOneWidget);
    expect(m.onboarded, isFalse);
    Future<void> select(String title, String choice) async {
      final item = find.text(title);
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      expect(
        find.ancestor(of: item, matching: find.byType(NexioMorphMenu)),
        findsOneWidget,
      );
      await t.tap(item);
      await t.pumpAndSettle();
      await t.tap(find.text(choice));
      await t.pumpAndSettle();
    }

    await select('Main UI Style', 'Immersive');
    expect(m.prefs['mode'], 1);
    await select('Default Homepage', 'Today');
    expect(m.prefs['tab'], 0);
    await close(t);
    m.dispose();
  });

  testWidgets('terms and consent remain reachable at twice the font size', (
    t,
  ) async {
    setup(t, const Size(320, 568));
    final m = fixture()..prefs['onboarded'] = false;
    await show(t, m, const Welcome(), scale: 2);
    await t.pump(const Duration(seconds: 2));
    await t.tapAt(const Offset(160, 515));
    await t.pumpAndSettle();
    Future<void> press(Finder item) async {
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await press(find.text('继续'));
    final link = find.text('《Nexio 课程表隐私政策》');
    await t.dragUntilVisible(
      link,
      find.byType(ListView).last,
      const Offset(0, -130),
    );
    await t.pumpAndSettle();
    expect(link.hitTestable(), findsOneWidget);
    await press(find.textContaining('我已阅读'));
    await press(find.text('继续'));
    expect(find.text('基础设置'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
    m.dispose();
  });

  testWidgets('each setup icon plays its original frames once', (t) async {
    setup(t, const Size(390, 844));
    final m = fixture()..prefs['onboarded'] = false;
    await t.pumpWidget(NexioApp(model: m));
    await t.pump(const Duration(seconds: 2));

    Future<void> checkIcon(int frames) async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 360));
      await t.pump();
      await t.pump(const Duration(milliseconds: 240));
      RawLottie icon() => t.widget<RawLottie>(find.byType(RawLottie));
      final composition = icon().composition!;
      expect(composition.frameRate, 60);
      expect(composition.durationFrames.round(), frames);
      expect(composition.images, isEmpty);
      expect(composition.fonts, isEmpty);
      expect(t.getSize(find.byType(RawLottie)), const Size.square(70));
      final middle = icon().progress;
      expect(middle, inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 180));
      expect(icon().progress, greaterThan(middle));
      await t.pump(const Duration(seconds: 2));
      expect(icon().progress, 1);
      expect(icon().composition, same(composition));
    }

    await t.tapAt(const Offset(195, 696));
    await checkIcon(71);
    await t.tap(find.text('继续'));
    await checkIcon(85);
    await t.tap(find.textContaining('我已阅读'));
    await t.pumpAndSettle();
    await t.tap(find.text('继续'));
    await checkIcon(94);
    await close(t);
    m.dispose();
  });

  testWidgets(
    'reduced motion completes every step without a transition or a running clock',
    (t) async {
      setup(t, const Size(390, 844));
      final dispatcher = t.binding.platformDispatcher;
      dispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
      final m = fixture()..prefs['onboarded'] = false;
      await t.pumpWidget(NexioApp(model: m));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(195, 696));
      await t.pump();
      expect(find.text('设置语言'), findsOneWidget);
      expect(find.byKey(const ValueKey('language-morph')), findsNothing);
      expect(
        t.widget<LottieBuilder>(find.byType(LottieBuilder)).animate,
        isFalse,
      );
      Future<void> next(String label) async {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      await next('继续');
      await t.tap(find.textContaining('我已阅读'));
      await t.pumpAndSettle();
      await next('继续');
      await next('继续');
      await next('开始使用');
      expect(m.onboarded, isTrue);
      expect(find.byType(Home), findsOneWidget);
      expect(find.byType(Welcome), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse);
      await close(t);
      m.dispose();
    },
  );
}
