import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/widget_appearance.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/widget_editor.dart';
import 'package:xzitpocket/ui/widget_preview.dart';
import 'package:xzitpocket/ui/widget_preview_data.dart';
import 'package:xzitpocket/ui/widget_wallpaper.dart';
import 'package:xzitpocket/ui/widgets.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test(
    'native display settings have the cropped image, never the full photo or crop',
    () {
      final widget = WidgetKind.pair.apply(
        {'agenda': false, 'theme': 1},
        {
          'theme': 2,
          'wallpaper': 'private.img',
          'image': 'thumbnail.png',
          'wallScale': 2.0,
          'hideDarkPhoto': true,
          'ink': 0x80112233,
          'opacity': 0,
        },
      );
      final native = widgetDisplay(widget);
      expect(native, {
        'theme': 1,
        'agenda': false,
        'faces': {
          'pair': {
            'theme': 2,
            'image': 'thumbnail.png',
            'opacity': 0,
            'hideDarkPhoto': true,
            'ink': 0x80112233,
          },
        },
      });
      expect(WidgetKind.schedule.appearance(widget)['theme'], 1);
      expect(WidgetKind.pair.appearance(widget)['theme'], 2);
      expect(widgetImages(widget), {'private.img', 'thumbnail.png'});
    },
  );

  test(
    'wide and square backgrounds retain the selected crop and fit the system image limit',
    () async {
      final dir = await Directory.systemTemp.createTemp('widget-crop-');
      addTearDown(() => dir.delete(recursive: true));
      final source = File('${dir.path}/source.png');
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.red, BlendMode.src);
      canvas.drawRect(
        const Rect.fromLTWH(300, 0, 300, 120),
        Paint()..color = Colors.blue,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(600, 120);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await source.writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
      picture.dispose();
      for (final kind in WidgetKind.values) {
        final bytes = await widgetBackground(source, {
          'wallAspect': 5.0,
          'wallX': kind.square ? 1.0 : -1.0,
        }, kind);
        expect(bytes.length, lessThan(1024 * 1024));
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final pic = frame.image;
        expect(pic.width, kind.square ? 320 : 688);
        expect(pic.height, 320);
        final pixels = await pic.toByteData();
        final expected = kind.square ? Colors.blue : Colors.red;
        final middle = (160 * pic.width + pic.width ~/ 2) * 4;
        expect(pixels!.getUint8(middle), closeTo(expected.r * 255, 2));
        expect(pixels.getUint8(middle + 2), closeTo(expected.b * 255, 2));
        pic.dispose();
        codec.dispose();
      }
    },
  );

  testWidgets('desktop preview switches ink and photo with system brightness', (
    t,
  ) async {
    setup(t, const Size(390, 830));
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final m = fixture();
    addTearDown(m.dispose);
    const style = {
      'theme': 1,
      'image': 'widget-abcdef.png',
      'ink': 0x80112233,
      'hideDarkPhoto': true,
    };
    await show(
      t,
      m,
      Builder(
        builder: (c) =>
            WidgetPreview(WidgetKind.pair, style, WidgetPreviewData(c)),
      ),
    );
    Color? titleInk() => t.widget<Text>(find.text('早读')).style?.color;
    expect(find.byType(WidgetWallpaper), findsOneWidget);
    expect(titleInk(), const Color(0x80112233));
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    expect(find.byType(WidgetWallpaper), findsNothing);
    expect(titleInk(), Colors.white);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    expect(find.byType(WidgetWallpaper), findsOneWidget);
    expect(titleInk(), const Color(0x80112233));
    await close(t);
  });

  testWidgets(
    'empty library previews all four examples without adding classes',
    (t) async {
      setup(t, const Size(390, 830));
      final model = AppModel(
        persistent: false,
        clock: () => DateTime(2026, 12, 21, 8, 59, 59, 950),
      );
      addTearDown(model.dispose);
      await show(t, model, const WidgetsPage());
      WidgetPreview face() =>
          t.widget<WidgetPreview>(find.byType(WidgetPreview));
      final preview = face().data;
      expect(find.text('今天 / 周五'), findsOneWidget);
      expect(find.text('25分钟结束'), findsOneWidget);
      for (final (title, example) in [
        ('今明课程', '线性代数'),
        ('今日课程', '还剩 2 节课'),
        ('小尺寸', '高等数学'),
      ]) {
        await t.tap(find.byTooltip(title));
        await t.pumpAndSettle();
        expect(find.text(example), findsOneWidget);
        expect(face().data, same(preview));
        if (title == '今明课程') {
          expect(find.text('14:00-15:35'), findsOneWidget);
          expect(find.text('B205 李老师'), findsOneWidget);
        }
      }
      await t.tap(find.text('自定义'));
      await t.pumpAndSettle();
      expect(face().data, same(preview));
      expect(model.schedule.courses, isEmpty);
      expect(model.library.agenda, isEmpty);
      await close(t);
    },
  );

  testWidgets('drag rotates the preview and only blurs moving pages', (
    t,
  ) async {
    setup(t, const Size(390, 830));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const WidgetsPage());
    final gallery = find.byKey(const ValueKey('widget-gallery'));
    bool blurred() => t
        .widgetList<ImageFiltered>(
          find.descendant(of: gallery, matching: find.byType(ImageFiltered)),
        )
        .any((f) => f.enabled);
    expect(blurred(), isFalse);
    final gesture = await t.startGesture(t.getCenter(gallery));
    await gesture.moveBy(const Offset(-148, 0));
    await t.pump();
    expect(blurred(), isTrue);
    expect(
      t
          .widgetList<Transform>(
            find.descendant(of: gallery, matching: find.byType(Transform)),
          )
          .any((w) => w.transform.entry(0, 2).abs() > .2),
      isTrue,
    );
    await gesture.moveBy(const Offset(-130, 0));
    await gesture.up();
    await t.pumpAndSettle();
    expect(blurred(), isFalse);
    expect(
      t.widget<WidgetPreview>(find.byType(WidgetPreview)).kind,
      WidgetKind.pair,
    );
    await close(t);
  });

  for (final size in [
    const Size(320, 590),
    const Size(390, 844),
    const Size(768, 352),
    const Size(1140, 760),
  ]) {
    testWidgets(
      'wallpaper editor header, hero flight, cancel and per-face Apply at $size',
      (t) async {
        setup(t, size);
        final m = fixture();
        addTearDown(m.dispose);
        await show(
          t,
          m,
          const WidgetsPage(),
          scale: size.width == 320 ? 1.5 : 1,
        );
        Future<void> open() async {
          await t.tap(find.text('自定义'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 160));
          expect(find.byType(WidgetEditor), findsOneWidget);
          expect(
            ModalRoute.of(
              t.element(find.byType(WidgetEditor)),
            )!.animation!.value,
            inExclusiveRange(0, 1),
          );
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('自定义')));
          await t.pumpAndSettle();
          final dismiss = find.byTooltip('关闭');
          expect(
            t.getRect(dismiss).overlaps(t.getRect(find.text('自定义'))),
            isFalse,
          );
          expect(dismiss.hitTestable(), findsOneWidget);
          final theme = find.text('深色模式');
          await t.ensureVisible(theme);
          await t.pumpAndSettle();
          await t.tap(theme);
          await t.pumpAndSettle();
        }

        await open();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(WidgetEditor), findsOneWidget);
        await t.tap(find.text('取消'));
        await t.pumpAndSettle();
        expect(m.prefs['widget'], isNull);
        await open();
        await t.tap(find.text('应用'));
        await t.pumpAndSettle();
        final data = object(m.prefs['widget']);
        expect(WidgetKind.schedule.appearance(data)['theme'], 2);
        expect(WidgetKind.compact.appearance(data)['theme'], 0);
        expect(find.byType(WidgetEditor), findsNothing);
        await close(t);
      },
    );
  }
}
