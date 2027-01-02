import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/appearance.dart';
import 'package:xzitpocket/ui/chrome.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  SystemUiOverlayStyle bars(WidgetTester t) => t
      .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      )
      .last
      .value;

  testWidgets('home actions match Android spacing, tints and symbol sizes', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const Home());
    Finder icon(NexioSymbol symbol) => find.byWidgetPredicate(
      (widget) => widget is NexioIcon && widget.symbol == symbol,
    );
    void check(NexioSymbol action, double size, double alpha) {
      final button = icon(action);
      final more = icon(NexioSymbol.more);
      final arrow = t.widget<NexioIcon>(icon(NexioSymbol.arrowUpDown));
      expect(arrow.color, Colors.black.withValues(alpha: alpha));
      expect(t.getSize(button), Size.square(size));
      expect(t.getSize(more), const Size.square(23));
      expect(t.getCenter(more), const Offset(324, 26));
      expect(t.getCenter(button), const Offset(273, 26));
      final controls = t.widgetList<SoftGlass>(
        find.descendant(
          of: find.byType(ScheduleGlyph),
          matching: find.byType(SoftGlass),
        ),
      );
      expect(controls.length, 2);
      for (final glass in controls) {
        expect(glass.control, GlassControl.toolbar);
        expect(glass.blur, 6);
      }
      expect(
        t.widget<NexioIcon>(button).color,
        Colors.black.withValues(alpha: .85),
      );
    }

    check(NexioSymbol.convertFile, 27, .6);
    expect(t.getRect(weekdayRow).top, 52);
    final grid = find.descendant(
      of: find.byType(WeekScrollView),
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      t
          .widget<SingleChildScrollView>(grid)
          .padding!
          .resolve(TextDirection.ltr)
          .top,
      t.getRect(weekdayRow).bottom + 2,
    );
    await t.tap(find.text('今日'));
    await t.pumpAndSettle();
    check(NexioSymbol.add, 23, .5);
    await close(t);
  });

  for (final dark in [false, true]) {
    final ink = dark ? const Color(0xff161616) : Colors.white;
    final expected = dark ? Brightness.dark : Brightness.light;
    testWidgets(
      'stale wallpaper brightness cannot override the app theme (dark = $dark)',
      (t) async {
        setup(t, const Size(360, 780));
        final model = fixture(dark: dark);
        addTearDown(model.dispose);
        model.style.addAll({'wallpaper': '', 'wallLuma': dark ? .9 : .1});
        await show(t, model, const Home());
        await t.pumpAndSettle();
        final page = t.element(find.byType(Home));
        expect(ScheduleChrome(page, model.style).dark, dark);
        expect(
          bars(t).statusBarIconBrightness,
          dark ? Brightness.light : Brightness.dark,
        );
        await close(t);
      },
    );

    testWidgets(
      'wallpaper leaves the date and live outline at the schedule accent (dark = $dark)',
      (t) async {
        setup(t, const Size(360, 780));
        final model = fixture();
        addTearDown(model.dispose);
        final live = model.schedule.courses.first.copy(last: 2);
        model.schedule.courses
          ..clear()
          ..add(live);
        model.library.appearance = {
          'wallpaper': 'wallpaper-ab.img',
          'wallLuma': dark ? .1 : .9,
        };
        await t.pumpWidget(NexioApp(model: model));
        await t.pumpAndSettle();
        void check(Color accent) {
          final day = find.descendant(
            of: weekdayRow,
            matching: find.text('周一'),
          );
          expect(t.widget<Text>(day).style?.color, accent);
          final box = t.widget<DecoratedBox>(
            find.byKey(ValueKey('live-${live.id}')),
          );
          final shape = (box.decoration as ShapeDecoration).shape;
          expect((shape as RoundedSuperellipseBorder).side.color, accent);
        }

        check(nexioBlue);
        model.prefs['systemColors'] = {
          'light': {'primary': 0xff356375},
          'dark': {'primary': 0xffa6cbee},
        };
        model.put('monet', true);
        await t.pumpAndSettle();
        check(dark ? const Color(0xffa6cbee) : const Color(0xff356375));
        await close(t);
      },
    );

    testWidgets(
      'automatic wallpaper uses page tones for text, actions and dates (dark=$dark)',
      (t) async {
        setup(t, const Size(360, 780));
        final model = fixture(dark: dark);
        addTearDown(model.dispose);
        model.library.appearance = {
          'wallpaper': 'wallpaper-ab.img',
          'wallLuma': dark ? .9 : .1,
        };
        await show(t, model, const Home());
        void colors(Color main, Color detail) {
          expect(t.widget<Text>(find.text('第1周').first).style?.color, main);
          final day = find.descendant(
            of: weekdayRow,
            matching: find.text('周二'),
          );
          expect(t.widget<Text>(day).style?.color, main);
          final date = find.descendant(
            of: weekdayRow,
            matching: find.text('12/22'),
          );
          expect(t.widget<Text>(date).style?.color, detail);
          final icon = t.widget<NexioIcon>(
            find.byWidgetPredicate(
              (w) => w is NexioIcon && w.symbol == NexioSymbol.convertFile,
            ),
          );
          expect(
            icon.color,
            (dark ? Colors.black : Colors.white).withValues(alpha: .85),
          );
        }

        colors(
          dark ? Colors.black : const Color(0xfff2f2f2),
          (dark ? Colors.black : Colors.white).withValues(alpha: .4),
        );
        model.prefs['systemColors'] = {
          dark ? 'light' : 'dark': {
            'primary': 0xff6587ed,
            'onSurface': 0xff338877,
            'onSurfaceVariant': 0xff613769,
          },
        };
        model.put('monet', true);
        await t.pumpAndSettle();
        colors(const Color(0xff338877), const Color(0xff613769));
        await close(t);
      },
    );

    testWidgets(
      'custom ink and tinted buttons match the preview on tablets (dark = $dark)',
      (t) async {
        setup(t, const Size(1080, 800));
        final model = fixture(dark: dark);
        model.library.appearance = {'ink': ink.toARGB32(), 'timeline': true};
        await show(t, model, const Home());
        void header() {
          final title = t.widget<Text>(find.text('第1周').first);
          expect(title.style?.color, ink);
          final week = find.byKey(const ValueKey('home-page-1'));
          for (final symbol in [NexioSymbol.background, NexioSymbol.gridView]) {
            final icon = t
                .widgetList<NexioIcon>(
                  find.descendant(of: week, matching: find.byType(NexioIcon)),
                )
                .firstWhere((e) => e.symbol == symbol);
            expect(icon.color, ink);
          }
          final today = find.byKey(const ValueKey('home-page-0'));
          final buttons = t
              .widgetList<ScheduleGlyph>(
                find.descendant(of: week, matching: find.byType(ScheduleGlyph)),
              )
              .toList();
          expect(buttons.length, greaterThanOrEqualTo(2));
          for (final button in buttons) {
            final fade = t.widget<FadeTransition>(
              find.descendant(
                of: find.byWidget(button),
                matching: find.byType(FadeTransition),
              ),
            );
            expect(fade.opacity.value, 1);
            expect(button.chrome.ink, ink);
            expect(
              button.chrome.glassTint!.computeLuminance(),
              dark ? greaterThan(.75) : lessThan(.25),
            );
          }
          // In a split layout Today has its own app-colored background.
          for (final button in t.widgetList<ScheduleGlyph>(
            find.descendant(of: today, matching: find.byType(ScheduleGlyph)),
          )) {
            expect(button.chrome.custom, isFalse);
            expect(button.chrome.systemDark, dark);
            expect(button.chrome.glassTint, isNull);
          }
        }

        header();
        expect(bars(t).statusBarIconBrightness, expected);
        await close(t);
        await show(t, model, const AppearancePage(week: 1));
        header();
        expect(bars(t).statusBarIconBrightness, Brightness.light);
        await close(t);
        model.dispose();
      },
    );
    testWidgets('switching to Today restores app brightness (dark = $dark)', (
      t,
    ) async {
      setup(t, const Size(390, 844));
      final model = fixture(dark: dark);
      model.library.appearance = {'ink': ink.toARGB32()};
      await show(t, model, const Home());
      expect(bars(t).statusBarIconBrightness, expected);
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      expect(
        bars(t).statusBarIconBrightness,
        dark ? Brightness.light : Brightness.dark,
      );
      await t.tap(find.text('课程表'));
      await t.pumpAndSettle();
      expect(bars(t).statusBarIconBrightness, expected);
      await close(t);
      model.dispose();
    });
  }
  testWidgets(
    'a vertical gesture moves the grid with the threshold-crossing event',
    (t) async {
      setup(t, const Size(390, 710));
      final model = fixture()..style['rowHeight'] = 90.0;
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await t.pumpAndSettle();
      final grid = find
          .descendant(
            of: find.byKey(const ValueKey('home-page-1')),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      final controller = t.widget<SingleChildScrollView>(grid).controller!;
      final finger = await t.startGesture(const Offset(302, 430));
      await finger.moveBy(const Offset(0, -2));
      await t.pump();
      expect(controller.offset, 0);
      await finger.moveBy(const Offset(0, -23));
      await t.pump(const Duration(milliseconds: 16));
      expect(controller.offset, greaterThan(0));
      await finger.up();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('pending-slot')), findsNothing);
      await close(t);
    },
  );

  testWidgets('an empty wallpaper does not activate stationary header blur', (
    t,
  ) async {
    setup(t, const Size(390, 720));
    final m = fixture()..style['wallpaper'] = 'wallpaper-9.img';
    addTearDown(m.dispose);
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await show(
      t,
      m,
      ValueListenableBuilder(
        valueListenable: loading,
        child: const Home(),
        builder: (_, pending, page) => GlassBackdrop(
          loading: pending,
          enabled: false,
          revision: 1,
          background: const ColoredBox(color: Colors.blue),
          child: page!,
        ),
      ),
    );
    await t.pumpAndSettle();
    final shade = find.descendant(
      of: find.byKey(const ValueKey('home-page-1')),
      matching: find.byType(ScheduleBarShade),
    );
    final fade = find.descendant(
      of: shade,
      matching: find.byType(FadeTransition),
    );
    double opacity() => t.widget<FadeTransition>(fade).opacity.value;
    expect(opacity(), 0);
    loading.value = false;
    await t.pump();
    expect(opacity(), 1);
    loading.value = true;
    await t.pump();
    expect(opacity(), 0);
    await close(t);
  });

  testWidgets('wallpaper headers use the selected blur or a scrolling mask', (
    t,
  ) async {
    setup(t, const Size(390, 720));
    final m = fixture();
    addTearDown(m.dispose);
    m.library.appearance = {'wallpaper': 'wallpaper-9.img', 'rowHeight': 92.0};
    await show(t, m, const Home());
    await t.pumpAndSettle();
    final week = find.byKey(const ValueKey('home-page-1'));
    final shade = find.descendant(
      of: week,
      matching: find.byType(ScheduleBarShade),
    );
    final blur = find.descendant(
      of: shade,
      matching: find.byType(ProgressiveBlur),
    );
    final normal = t.getSize(shade).height;
    expect(t.widget<ProgressiveBlur>(blur).style, ProgressiveBlurStyle.radial);
    m.put('couiBlur', true);
    await t.pumpAndSettle();
    expect(t.widget<ProgressiveBlur>(blur).style, ProgressiveBlurStyle.coui);
    expect(t.getSize(shade).height, normal - 8);
    m.put('material', GlassMaterial.solid.index);
    await t.pumpAndSettle();
    expect(blur, findsNothing);
    expect(
      find.descendant(of: shade, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final alpha = t
        .widget<FadeTransition>(
          find.descendant(of: shade, matching: find.byType(FadeTransition)),
        )
        .opacity;
    expect(alpha.value, 0);
    await t.dragFrom(const Offset(295, 510), const Offset(0, -160));
    await t.pumpAndSettle();
    expect(alpha.value, 1);
    await close(t);
  });

  for (final wall in [false, true]) {
    testWidgets(
      'weekday names stay pinned while the grid scrolls under the shared glass (wallpaper=$wall)',
      (t) async {
        setup(t, const Size(390, 720));
        final m = fixture();
        addTearDown(m.dispose);
        m.library.appearance = {
          'rowHeight': 91.0,
          if (wall) 'wallpaper': 'wallpaper-9.img',
        };
        await show(t, m, const Home());
        await t.pumpAndSettle();
        final week = find.byKey(const ValueKey('home-page-1'));
        final shade = find.descendant(
          of: week,
          matching: find.byType(ScheduleBarShade),
        );
        final fade = find.descendant(
          of: shade,
          matching: find.byType(FadeTransition),
        );
        final blur = t.widget<ProgressiveBlur>(
          find.descendant(of: shade, matching: find.byType(ProgressiveBlur)),
        );
        expect(
          t.getRect(shade).bottom,
          closeTo(t.getRect(weekdayRow).bottom + 28, .1),
        );
        expect(blur.fadeStart, 0);
        expect(blur.tintOpacity, .2);
        final header = t.widget<FadeTransition>(fade).opacity;
        final glass = find.descendant(
          of: week,
          matching: find.byType(ScheduleGlyph),
        );
        final buttons = t.widgetList<FadeTransition>(
          find.descendant(of: glass, matching: find.byType(FadeTransition)),
        );
        final motion = buttons.first.opacity;
        expect(motion.value, 0);
        for (final button in buttons) {
          expect(button.opacity, same(motion));
        }
        expect(header, same(wall ? kAlwaysCompleteAnimation : motion));
        final viewport = find
            .descendant(of: week, matching: find.byType(SingleChildScrollView))
            .first;
        final scroll = t.widget<SingleChildScrollView>(viewport).controller!;
        final day = find.text('周二');
        final before = t.getCenter(day);
        final title = t.getTopLeft(find.text('第1周'));
        expect(t.getTopLeft(viewport).dy, lessThan(title.dy));
        scroll.jumpTo(10);
        await t.pumpAndSettle();
        expect(motion.value, 0);
        scroll.jumpTo(140);
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(motion.value, inExclusiveRange(0, 1));
        await t.pumpAndSettle();
        expect(motion.value, 1);
        expect(t.getCenter(day), before);
        expect(t.getTopLeft(find.text('第1周')), title);
        await t.dragFrom(before, const Offset(0, 80));
        await t.pumpAndSettle();
        expect(scroll.offset, closeTo(140, .2));
        await t.tapAt(before);
        await t.pumpAndSettle();
        expect(t.getCenter(day), before);
        expect(scroll.offset, closeTo(140, .2));
        await t.tap(find.text('今日'));
        await finishDaySwipe(t);
        expect(weekdayRow, findsNothing);
        await t.tap(find.text('课程表'));
        await t.pumpAndSettle();
        expect(motion.value, 1);
        scroll.jumpTo(0);
        await t.pumpAndSettle();
        expect(motion.value, 0);
        await close(t);
      },
    );
  }
}
