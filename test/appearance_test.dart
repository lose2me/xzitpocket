import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/schedule_json.dart';
import 'package:xzitpocket/ui/appearance.dart';
import 'package:xzitpocket/ui/appearance_controls.dart';
import 'package:xzitpocket/ui/chrome.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/wallpaper.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test(
    'crop covers every rotated viewport and keeps the pinch anchor stable',
    () {
      for (final ratio in [.15, .5, 1.0, 4.0, 18.0]) {
        var style = <String, dynamic>{'wallAspect': ratio};
        for (final size in [
          const Size(360, 780),
          const Size(1270, 740),
          const Size(320, 590),
        ]) {
          final center = size.center(Offset.zero);
          final crop = WallpaperCrop.from(style);
          final image = crop.frame(size);
          final scaled = crop.transform(size, center, center, 1.6);
          final zoom = WallpaperCrop.from({...style, ...scaled}).frame(size);
          expect(
            (center - zoom.topLeft).distance,
            closeTo((center - image.topLeft).distance * 1.6, .001),
          );
          for (final amount in [0.0, 1.5, 10.0, -2.0]) {
            final update = crop.transform(
              size,
              center,
              const Offset(4100, -2800),
              amount,
            );
            style = {...style, ...update};
            final rect = WallpaperCrop.from(style).frame(size);
            expect(rect.left, lessThanOrEqualTo(.001));
            expect(rect.top, lessThanOrEqualTo(.001));
            expect(rect.right, greaterThanOrEqualTo(size.width - .001));
            expect(rect.bottom, greaterThanOrEqualTo(size.height - .001));
          }
        }
      }
    },
  );

  test(
    'photo sample detects extreme light and dark images and rejects oversized data',
    () async {
      for (final (color, expected) in [
        (Colors.black, 0.0),
        (Colors.white, 1.0),
        (const Color(0xff808080), 128 / 255),
        (const Color(0xff00d000), .587 * 208 / 255),
        (const Color(0x80ffffff), 128 / 255),
      ]) {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawColor(color, BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(234, 117);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        final sample = await inspectWallpaper(png!.buffer.asUint8List());
        expect(sample.aspect, 2);
        expect(sample.luma, closeTo(expected, .0001));
      }
      await expectLater(inspectWallpaper(Uint8List(0)), throwsFormatException);
      await expectLater(
        inspectWallpaper(Uint8List(24 * 1024 * 1024 + 1)),
        throwsFormatException,
      );
    },
  );

  test('wallpaper brightness samples the centre of each grid cell', () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..drawColor(Colors.black, BlendMode.src);
    final white = Paint()..color = Colors.white;
    for (var y = 0; y < 16; y++) {
      for (var x = 0; x < 16; x++) {
        canvas.drawRect(Rect.fromLTWH(x * 4.0 + 2, y * 2.0 + 1, 1, 1), white);
      }
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(64, 32);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    final info = await inspectWallpaper(png!.buffer.asUint8List());
    expect(info.luma, 1);
  });

  test(
    'wallpaper metadata stays local even with a syntactically valid name',
    () {
      final style = <String, dynamic>{
        'wallpaper': 'wallpaper-b1d3.img',
        'wallScale': 18,
        'wallAspect': 4,
        'wallLuma': 4,
        'wallX': -80,
        'wallY': 90,
        'cardGlass': true,
        'edgeThickness': 1.5,
        'gridLines': true,
      };
      final local = ScheduleJson.appearance(style, local: true);
      expect(local['wallScale'], 5.0);
      expect(local['wallLuma'], 1.0);
      expect(local['wallX'], -1.0);
      expect(local['wallY'], 1.0);
      expect(ScheduleJson.appearance(local), {
        'cardGlass': true,
        'edgeThickness': 1.5,
        'gridLines': true,
      });
    },
  );

  testWidgets(
    'a failed dark wallpaper keeps its editor and a readable backdrop',
    (t) async {
      final model = fixture()..files = Directory.systemTemp;
      final name = 'wallpaper-${newId()}.img';
      final provider = ResizeImage(
        FileImage(File('${model.files!.path}/$name')),
        width: 1920,
        height: 1920,
        policy: ResizeImagePolicy.fit,
      );
      final key = await provider.obtainKey(ImageConfiguration.empty);
      final decoded = Completer<ImageInfo>();
      imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(decoded.future),
      );
      addTearDown(() => imageCache.evict(key));
      final motion = ValueNotifier(0);
      addTearDown(model.dispose);
      addTearDown(motion.dispose);
      await show(
        t,
        model,
        Wallpaper(
          style: {'wallpaper': name, 'wallLuma': .1},
          motion: motion,
          preview: false,
          child: const Scaffold(body: TextField()),
        ),
      );
      expect(t.widget<Image>(find.byType(Image)).image, provider);
      final editor = t.state(find.byType(TextField));
      await t.enterText(find.byType(TextField), '课程备注');
      decoded.completeError(const FormatException('Invalid image'));
      await t.pump();
      final scene = t.widget<GlassBackdrop>(find.byType(GlassBackdrop));
      expect(scene.loading, isTrue);
      expect((scene.background as ColoredBox).color, Colors.black);
      expect(t.state(find.byType(TextField)), same(editor));
      expect(find.text('课程备注'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'night mode hides the photo and its text palette without losing the crop',
    (t) async {
      setup(t, const Size(390, 830));
      t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      final m = fixture();
      addTearDown(m.dispose);
      final saved = ScheduleJson.appearance({
        'wallpaper': 'wallpaper-abc.img',
        'hideDarkPhoto': true,
        'ink': 0xff123456,
        'cardInk': 0xff234567,
        'wallScale': 2.5,
        'wallX': .4,
      }, local: true);
      m.library.appearance = saved;
      await show(t, m, const Home());
      Json visible() => t.widget<Wallpaper>(find.byType(Wallpaper).first).style;
      expect(visible()['wallpaper'], 'wallpaper-abc.img');
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pumpAndSettle();
      for (final key in ['wallpaper', 'ink', 'cardInk']) {
        expect(visible().containsKey(key), isFalse);
      }
      expect(m.style['wallpaper'], 'wallpaper-abc.img');
      final page = t.element(find.byType(Wallpaper).first);
      expect(Theme.of(page).brightness, Brightness.dark);
      expect(Scaffold.of(page).widget.backgroundColor, Colors.black);
      t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await t.pumpAndSettle();
      expect(Theme.of(page).brightness, Brightness.light);
      expect(visible()['wallScale'], 2.5);
      expect(visible()['wallX'], .4);
      expect(visible()['ink'], 0xff123456);
      expect(visible()['cardInk'], 0xff234567);
      await close(t);
    },
  );

  Finder press(String text) => find
      .byWidgetPredicate((w) => w is NexioPress && w.label == text)
      .hitTestable();
  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target.first);
    await t.pumpAndSettle();
  }

  Widget launcher() => Scaffold(
    body: Builder(
      builder: (c) => TextButton(
        onPressed: () => AppearancePage.open(c, 1),
        child: const Text('open'),
      ),
    ),
  );

  testWidgets(
    'editor toolbar and tools follow the preview in both directions',
    (t) async {
      setup(t, const Size(360, 780));
      t.view.padding = t.view.viewPadding = const FakeViewPadding(
        top: 68,
        bottom: 48,
      );
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, launcher());
      final tool = find.byKey(const ValueKey('自定义'));
      final preview = find.byKey(const ValueKey('appearance-preview'));
      final filter = find.ancestor(
        of: tool,
        matching: find.byType(ImageFiltered),
      );
      const curve = Cubic(.3, .5, .2, 1);
      void motion(double remaining) {
        expect(t.getCenter(tool).dy, closeTo(700 + 80 * remaining, .1));
        expect(
          t.getCenter(find.text('取消')).dx,
          closeTo(62 - 59 * remaining, .1),
        );
        expect(t.widget<ImageFiltered>(filter).enabled, remaining > 0);
      }

      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 95));
      motion(1 - curve.transform(.25));
      await t.pumpAndSettle();
      motion(0);
      expect(t.getBottomRight(preview).dy, lessThan(t.getTopLeft(tool).dy));
      expect(t.getBottomRight(tool).dy, lessThan(780 - 48));
      await t.tap(find.text('取消'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 125));
      motion(curve.transform(.25));
      await t.pumpAndSettle();
      expect(tool, findsNothing);
      await close(t);
    },
  );

  testWidgets('reduced motion opens the editor directly at 75% when it fits', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, launcher());
    await t.tap(find.text('open'));
    await t.pump();
    final preview = find.byKey(const ValueKey('appearance-preview'));
    expect(t.getTopLeft(preview).dx, closeTo(390 * .125, .1));
    expect(t.getTopLeft(preview).dy, closeTo(844 * .145 - 50 / 7, .1));
    expect(t.getCenter(find.text('取消')).dx, closeTo(62, .1));
    await close(t);
  });

  testWidgets(
    'preview shares the real home panes, cancelling and applying are separate',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, launcher());
      for (final save in [false, true]) {
        await tap(t, find.text('open'));
        expect(find.byType(Home), findsOneWidget);
        expect(find.byKey(const ValueKey('nav-selection')), findsOneWidget);
        await tap(t, press('今日'));
        expect(find.byKey(const ValueKey('home-page-0')), findsOneWidget);
        await tap(t, press('课程表'));
        expect(find.text('第1周'), findsOneWidget);
        await tap(t, press('自定义'));
        final slider = find.byKey(const ValueKey('rowHeight'));
        await t.tapAt(t.getTopRight(slider) + const Offset(-44, 22));
        await t.pumpAndSettle();
        final preview = t.widget<Home>(find.byType(Home)).preview!;
        expect(preview.style.real('rowHeight'), greaterThan(54));
        expect(m.style, isEmpty);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(AppearanceControls), findsNothing);
        await tap(t, find.text(save ? '应用' : '取消'));
        expect(m.style, save ? preview.style : isEmpty);
        expect(m.style.containsKey('timeline'), isFalse);
      }
      await close(t);
    },
  );

  Finder number(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is NexioInlineNumber && w.label == label,
    ),
    matching: find.byType(TextField),
  );
  Finder control(String title) =>
      find.byWidgetPredicate((w) => w is MiuixSwitch && w.label == title);

  testWidgets('numeric edits update the preview in place above the keyboard', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const AppearancePage(week: 1), keyboard: 310);
    await tap(t, press('自定义'));
    final height = number('课程卡片高度');
    expect(t.getBottomLeft(height).dy, lessThan(470));
    Json draft() => t.widget<Home>(find.byType(Home)).preview!.style;
    await t.enterText(height, '77,1');
    await t.pump();
    expect(draft().real('rowHeight'), 77);
    expect(
      t.widget<MiuixSlider>(find.byKey(const ValueKey('rowHeight'))).value,
      77,
    );
    await t.enterText(height, '999');
    await t.pump();
    expect(draft().real('rowHeight'), 92);
    await t.enterText(height, '');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(height).controller!.text, '92');
    expect(find.byType(AlertDialog), findsNothing);
    expect(m.style, isEmpty);
    await close(t);
  });

  testWidgets(
    'the handle resizes independently of scrolling and nested menus',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const AppearancePage(week: 1));
      await tap(t, press('自定义'));
      final bar = find.descendant(
        of: find.byType(AppearanceControls),
        matching: find.text('自定义'),
      );
      final y = t.getCenter(bar).dy;
      await t.drag(find.text('课程卡片圆角'), const Offset(0, -120));
      await t.pumpAndSettle();
      expect(t.getCenter(bar).dy, y);
      await t.drag(bar, const Offset(0, -390));
      await t.pumpAndSettle();
      expect(t.getCenter(bar).dy, lessThan(y - 200));
      await t.ensureVisible(find.text('卡片内容对齐方式'));
      await t.pumpAndSettle();
      await tap(t, find.text('卡片内容对齐方式'));
      await tap(t, find.text('顶部居左'));
      expect(
        t.widget<Home>(find.byType(Home)).preview!.style.integer('align'),
        1,
      );
      expect(find.byType(AppearanceControls), findsOneWidget);
      expect(m.style, isEmpty);
      await close(t);
    },
  );

  testWidgets('timeline keeps inactive week settings visible and unchanged', (
    t,
  ) async {
    setup(t, const Size(1280, 1100));
    final m = fixture();
    addTearDown(m.dispose);
    m.library.appearance = {
      'timeline': true,
      'rowHeight': 64,
      'gridLines': true,
    };
    await show(t, m, const AppearancePage(week: 1));
    await tap(t, press('自定义'));
    final height = find.byKey(const ValueKey('rowHeight'));
    expect(t.widget<MiuixSlider>(height).onChanged, isNull);
    expect(number('课程卡片高度'), findsNothing);
    expect(number('课程卡片圆角'), findsOneWidget);
    for (final title in ['周视图网格线', '午休晚休分界线']) {
      final toggle = t.widget<MiuixSwitch>(control(title));
      expect(toggle.value, isTrue);
      expect(toggle.onChanged, isNull);
    }
    await tap(t, find.text('课表视图'));
    await tap(t, find.text('周视图'));
    expect(t.widget<MiuixSlider>(height).value, 64);
    expect(t.widget<MiuixSlider>(height).onChanged, isNotNull);
    expect(t.widget<MiuixSwitch>(control('周视图网格线')).onChanged, isNotNull);
    expect(m.style.flag('timeline'), isTrue);
    await close(t);
  });

  testWidgets('the frosted preset retains wallpaper card controls', (t) async {
    setup(t, const Size(1280, 1150));
    final m = fixture();
    addTearDown(m.dispose);
    m.prefs['material'] = GlassMaterial.frost.index;
    m.library.appearance = {'wallpaper': 'wallpaper-ab.img'};
    await show(t, m, const AppearancePage(week: 1));
    await tap(t, press('效果'));
    for (final key in ['blur', 'refraction', 'edgeThickness']) {
      expect(
        t.widget<MiuixSlider>(find.byKey(ValueKey(key))).onChanged,
        isNotNull,
        reason: key,
      );
    }
    await close(t);
  });

  testWidgets(
    'wallpaper brightness is signed and the rim preference survives solid mode',
    (t) async {
      setup(t, const Size(1280, 1150));
      final m = fixture();
      addTearDown(m.dispose);
      m.prefs['material'] = GlassMaterial.solid.index;
      m.library.appearance = {'wallpaper': 'wallpaper-ab.img'};
      await show(t, m, const AppearancePage(week: 1));
      await tap(t, press('效果'));
      final brightness = number('壁纸亮度');
      Json draft() => t.widget<Home>(find.byType(Home)).preview!.style;
      await t.enterText(brightness, '-30');
      await t.pump();
      expect(draft().real('brightness'), closeTo(.7, .001));
      await t.enterText(brightness, '17');
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(brightness).controller!.text, '+17');
      expect(draft().real('brightness'), closeTo(1.17, .001));
      for (final key in ['blur', 'refraction', 'edgeThickness']) {
        expect(
          t.widget<MiuixSlider>(find.byKey(ValueKey(key))).onChanged,
          isNull,
        );
      }
      await tap(t, control('高光描边'));
      expect(draft()['rim'], false);
      expect(m.style, {'wallpaper': 'wallpaper-ab.img'});
      await close(t);
    },
  );

  testWidgets(
    'week and today timeline controls do not change the saved appearance while editing',
    (t) async {
      setup(t, const Size(1200, 900));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const AppearancePage(week: 1));
      await tap(t, press('自定义'));
      final scroll = find.descendant(
        of: find.byType(AppearanceControls),
        matching: find.byType(CustomScrollView),
      );
      for (final title in ['课表视图', '今日视图']) {
        await t.drag(scroll, const Offset(0, -620));
        await t.pumpAndSettle();
        await t.ensureVisible(find.text(title));
        await t.pumpAndSettle();
        await tap(t, find.text(title));
        await tap(t, find.text('时间轴视图').last);
      }
      final preview = t.widget<Home>(find.byType(Home)).preview!;
      expect(preview.style.flag('timeline'), isTrue);
      expect(preview.style.flag('dayTimeline'), isTrue);
      expect(find.byKey(const ValueKey('hourHeight')), findsOneWidget);
      expect(find.byKey(const ValueKey('dayHourHeight')), findsOneWidget);
      expect(m.style, isEmpty);
      await close(t);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(780, 360),
    const Size(1280, 800),
  ]) {
    testWidgets(
      'appearance panels retain readable controls with large type on $size',
      (t) async {
        setup(t, size);
        final m = fixture(language: 4, dark: true);
        addTearDown(m.dispose);
        await show(t, m, const AppearancePage(week: 1), scale: 1.6);
        for (final name in ['效果', '自定义']) {
          await tap(t, find.byKey(ValueKey(name)));
          final panel = find.byType(AppearanceControls);
          expect(panel, findsOneWidget);
          if (name == '效果') {
            final target = find.byKey(const ValueKey('brightness'));
            if (target.evaluate().isEmpty) {
              await t.dragUntilVisible(
                target,
                find.descendant(
                  of: panel,
                  matching: find.byType(CustomScrollView),
                ),
                const Offset(0, -110),
                maxIteration: 8,
              );
              await t.pumpAndSettle();
            }
            final brightness = t.widget<MiuixSlider>(target);
            expect(brightness.onChanged, isNull);
          }
          final scroll = find.descendant(
            of: panel,
            matching: find.byType(CustomScrollView),
          );
          await t.drag(scroll, const Offset(0, -420));
          await t.pumpAndSettle();
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(panel, findsNothing);
        }
        await close(t);
      },
    );
  }

  testWidgets(
    'automatic wallpaper ink follows brightness and respects overrides',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const Scaffold());
      final c = t.element(find.byType(Scaffold));
      final style = <String, dynamic>{
        'wallpaper': 'wallpaper-ab.img',
        'wallLuma': .12,
      };
      expect(ScheduleChrome(c, style).dark, isTrue);
      expect(ScheduleChrome(c, {...style, 'wallLuma': 127 / 255}).dark, isTrue);
      expect(
        ScheduleChrome(c, {...style, 'wallLuma': 128 / 255}).dark,
        isFalse,
      );
      expect(ScheduleChrome(c, {...style, 'brightness': 1.5}).dark, isFalse);
      expect(ScheduleChrome(c, {...style, 'wallTheme': 1}).dark, isFalse);
      expect(ScheduleChrome(c, {...style, 'wallTheme': 2}).dark, isFalse);
      expect(ScheduleChrome(c, {...style, 'wallTheme': 3}).dark, isTrue);
      expect(ScheduleChrome(c, {...style, 'ink': 0xff161616}).dark, isFalse);
      await close(t);
    },
  );
}
