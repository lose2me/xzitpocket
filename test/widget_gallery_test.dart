import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/widget_appearance.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/widget_editor.dart';
import 'package:xzitpocket/ui/widget_preview.dart';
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
    'reuse a widget thumbnail only when its pixels and source are unchanged',
    () async {
      final dir = await Directory.systemTemp.createTemp('widget-reuse-');
      addTearDown(() => dir.delete(recursive: true));
      const saved = {'wallpaper': 'photo.img', 'image': 'rendered.png'};
      Future<bool> reuse(Json changes) =>
          canReuseWidgetImage(dir, saved, {...saved, ...changes});
      expect(await reuse({}), isFalse);
      final file = await File('${dir.path}/rendered.png').create();
      expect(await reuse({'scale': 1.2, 'theme': 2, 'opacity': .5}), isTrue);
      expect(await reuse({'wallBlur': 8, 'wallScale': 1}), isTrue);
      for (final edit in [
        {'wallpaper': 'other.img'},
        {'wallScale': 1.1},
        {'wallX': -.1},
        {'wallY': .2},
        {'wallBlur': 7},
      ]) {
        expect(await reuse(edit), isFalse, reason: '$edit');
      }
      await file.delete();
      expect(await reuse({}), isFalse);
    },
  );

  test(
    'widget export matches the Android box blur at the slider endpoints and default',
    () async {
      final dir = await Directory.systemTemp.createTemp('widget-edge-');
      addTearDown(() => dir.delete(recursive: true));
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      // Orthogonal red and green steps exercise both blur directions.
      for (var y = 0; y < 2; y++) {
        for (var x = 0; x < 2; x++) {
          canvas.drawRect(
            Rect.fromLTWH(344.0 * x, 160.0 * y, 344, 160),
            Paint()..color = Color.fromARGB(255, 255 * x, 255 * y, 0),
          );
        }
      }
      final picture = recorder.endRecording();
      final input = await picture.toImage(688, 320);
      picture.dispose();
      final file = File('${dir.path}/step.png');
      await file.writeAsBytes(
        (await input.toByteData(
          format: ui.ImageByteFormat.png,
        ))!.buffer.asUint8List(),
      );
      input.dispose();
      // e0733a6 pixels::blur_in_place, two passes with edge clamping and
      // integer truncation. At this density 1 dp stays below radius 2.
      const offsets = [-23, -16, -11, -7, -3, -1, 0, 2, 6, 10, 15, 22];
      const samples = {
        1: [0, 0, 0, 0, 0, 0, 255, 255, 255, 255, 255, 255],
        8: [0, 13, 37, 65, 100, 121, 132, 153, 189, 217, 241, 255],
        24: [57, 76, 91, 104, 117, 125, 128, 136, 149, 162, 177, 196],
      };
      for (final entry in samples.entries) {
        final bytes = await widgetBackground(file, {
          'wallAspect': 2.15,
          'wallBlur': entry.key,
        }, WidgetKind.schedule);
        // PNG colour type 6 stores alpha, type 2 omits the opaque channel.
        expect(bytes[25], entry.key == 1 ? 6 : 2);
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        final pixels = (await image.toByteData())!;
        image.dispose();
        for (final (i, offset) in offsets.indexed) {
          final p = ((160 + offset) * 688 + 344 + offset) * 4;
          for (final channel in [0, 1]) {
            expect(
              pixels.getUint8(p + channel),
              closeTo(entry.value[i], 1),
              reason: '${entry.key} dp at $offset, channel $channel',
            );
          }
          expect(pixels.getUint8(p + 3), 255);
        }
      }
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

  testWidgets(
    'the schedule preview uses the Android clock, title and countdown columns',
    (t) async {
      setup(t, const Size(390, 830));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const WidgetsPage());
      await t.pumpAndSettle();
      final gallery = find.byKey(const ValueKey('widget-gallery'));
      final card = t.getRect(
        find.descendant(of: gallery, matching: find.byType(NexioCard)).first,
      );
      final time = find.text('08:00\n09:35');
      expect(card.width, closeTo(340, .1));
      expect(t.getTopLeft(time).dx - card.left, closeTo(23, .5));
      expect(t.getTopLeft(find.text('高等数学')).dx - card.left, closeTo(82, .5));
      expect(
        card.right - t.getTopRight(find.text('25分钟结束')).dx,
        closeTo(23, .5),
      );
      expect(
        t.getTopLeft(find.text('大学英语')).dx,
        t.getTopLeft(find.text('高等数学')).dx,
      );
      expect(
        t.getTopLeft(find.text('25分钟结束')).dx,
        greaterThan(t.getTopRight(find.text('大学英语')).dx),
      );
      await close(t);
    },
  );

  testWidgets(
    'the next course preview separates time, location and remaining count',
    (t) async {
      setup(t, const Size(390, 830));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const WidgetPreview(WidgetKind.upcoming, {'theme': 1}));
      final time = find.text('08:00 - 09:35');
      final room = find.text('A301');
      final count = find.text('还剩 2 节课');
      final style = t.widget<Text>(time).style!;
      expect(style.fontSize, 14);
      expect(style.fontWeight, FontWeight.w500);
      expect(t.widget<Text>(room).style, style);
      expect(t.widget<Text>(count).style!.fontSize, 12);
      expect(t.widget<Text>(count).style!.color!.a, lessThan(style.color!.a));
      expect(t.getTopLeft(room).dx, t.getTopLeft(time).dx);
      expect(t.getTopLeft(time).dx - t.getTopLeft(count).dx, greaterThan(16));
      expect(t.getTopLeft(room).dy, greaterThan(t.getTopLeft(time).dy));
      await close(t);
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
    await show(t, m, const WidgetPreview(WidgetKind.pair, style));
    Color? titleInk() => t.widget<Text>(find.text('高等数学')).style?.color;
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

        if (title == '今明课程') {
          expect(find.text('14:00-15:35'), findsOneWidget);
          expect(find.text('B205｜李老师'), findsOneWidget);
        }
      }
      await t.tap(find.text('自定义'));
      await t.pumpAndSettle();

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
