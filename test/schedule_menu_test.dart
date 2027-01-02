import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course_groups.dart';
import 'package:xzitpocket/ui/course_group_card.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final menu = find.byType(NexioMorphMenu);
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the menu and sidebar open the manager with numbered groups in order',
    (t) async {
      for (final size in [const Size(390, 844), const Size(1194, 834)]) {
        setup(t, size);
        final model = fixture();
        for (final name in ['体育10', '体育2']) {
          model.schedule.saveGroup(name: name, color: 0xff009688);
        }
        await show(t, model, const Home());
        await tap(t, size.width < 600 ? menu : find.byTooltip('展开侧栏'));
        await tap(t, find.text('课程管理'));
        final cards = t.widgetList<CourseGroupCard>(
          find.byType(CourseGroupCard),
        );
        expect(cards.map((c) => c.group.name).take(2), ['体育2', '体育10']);
        await close(t);
        model.dispose();
      }
    },
  );

  testWidgets(
    'the second panel opens from the trigger on phones and short tablet windows',
    (t) async {
      for (final size in [const Size(360, 780), const Size(1194, 410)]) {
        setup(t, size);
        final m = fixture();
        await show(t, m, const Home());
        final anchor = t.getTopRight(menu);
        await tap(t, menu);
        final surface = find.byWidgetPredicate(
          (w) => w is SoftGlass && w.control == GlassControl.menu,
        );
        final lens = t.widget<SoftGlass>(surface);
        expect(lens.menuProgress, 1);
        expect(lens.effectiveBlur, 12);
        final bounds = t.getRect(surface);
        expect(bounds.topRight, anchor);
        final label = t.getRect(find.text('切换视图'));
        expect(bounds.intersect(label), label);
        await tap(t, find.text('切换视图'));
        expect(find.text('时间轴视图'), findsOneWidget);
        await tap(t, find.text('时间轴视图'));
        expect(m.style.flag('timeline'), isTrue);
        expect(m.style.flag('dayTimeline'), isFalse);
        await tap(t, find.bySemanticsLabel('今日'));
        await tap(t, menu);
        if (size.width > 1000) {
          expect(t.getTopRight(find.text('切换视图')).dx, lessThan(500));
        }
        await tap(t, find.text('切换视图'));
        await tap(t, find.text('时间轴视图'));
        expect(m.style.flag('dayTimeline'), isTrue);
        expect(m.style.flag('timeline'), isTrue);
        await close(t);
        m.dispose();
      }
    },
  );

  testWidgets('back unwinds the submenu, menu and only then the tab', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    await show(t, m, const Home());
    await tap(t, find.text('今日'));
    await tap(t, menu);
    await tap(t, find.text('切换视图'));
    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    await back();
    expect(find.text('时间轴视图'), findsNothing);
    expect(find.text('课程管理'), findsOneWidget);
    await back();
    expect(find.text('课程管理'), findsNothing);
    expect(find.byKey(const ValueKey('home-page-0')), findsOneWidget);
    await back();
    expect(find.byKey(const ValueKey('home-page-1')), findsOneWidget);
    await close(t);
    m.dispose();
  });
  testWidgets(
    'small windows and large fonts leave immersive settings reachable',
    (t) async {
      setup(t, const Size(320, 258));
      final m = fixture(language: 4);
      m.put('mode', 1);
      await show(t, m, const Home(), scale: 1.7);
      await tap(t, menu);
      final settings = find.text('Settings');
      await t.ensureVisible(settings);
      await t.pumpAndSettle();
      expect(settings.hitTestable(), findsOneWidget);
      await tap(t, settings);
      expect(find.text('Settings'), findsAtLeastNWidgets(1));
      expect(t.takeException(), isNull);
      await close(t);
      m.dispose();
    },
  );
}
