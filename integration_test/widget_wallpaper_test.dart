import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/domain/widget_appearance.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/widget_editor.dart';
import 'package:xzitpocket/ui/widget_preview.dart';
import 'package:xzitpocket/ui/widget_wallpaper.dart';
import 'package:xzitpocket/ui/widgets.dart';

class _Photo extends Device {
  @override
  Future<Uint8List?> pickImage({bool fromFiles = false}) async =>
      (await rootBundle.load(
        'assets/images/theme_preview_light.png',
      )).buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'widget export preserves alpha and matches the Android blur edge',
    (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      final dir = await Directory.systemTemp.createTemp('widget-alpha-');
      addTearDown(() => dir.delete(recursive: true));
      final source = File('${dir.path}/edge.png');
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        const Rect.fromLTWH(160, 0, 160, 320),
        Paint()..color = const Color(0x80ff0000),
      );
      final picture = recorder.endRecording();
      final input = await picture.toImage(320, 320);
      picture.dispose();
      final png = await input.toByteData(format: ui.ImageByteFormat.png);
      input.dispose();
      await source.writeAsBytes(Uint8List.sublistView(png!));
      Future<ByteData> render(int blur) async {
        final bytes = await widgetBackground(source, {
          'wallBlur': blur,
        }, WidgetKind.compact);
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        final pixels = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        image.dispose();
        return pixels!;
      }

      final edge = (160 * 320 + 160) * 4;
      final clear = await render(0);
      expect(clear.getUint8(edge - 1), 0);
      expect(clear.getUint8(edge), closeTo(255, 1));
      expect(clear.getUint8(edge + 3), closeTo(128, 1));
      // Two integer box filters over premultiplied red at radius 11.
      final blurred = await render(8);
      expect(blurred.getUint8(edge - 4), closeTo(60, 1));
      expect(blurred.getUint8(edge), closeTo(66, 1));
      expect(blurred.getUint8(edge + 3), 255);
    },
  );

  testWidgets(
    'a wallpaper is cropped on device, survives a cancelled edit and belongs to a single widget',
    (tester) async {
      await Strings.load();
      final dir = await Directory.systemTemp.createTemp('widget-photo-');
      addTearDown(() => dir.delete(recursive: true));
      final model = AppModel(device: _Photo(), persistent: false)..files = dir;
      addTearDown(model.dispose);
      await tester.pumpWidget(
        ModelScope(
          model: model,
          child: Strings(
            index: 0,
            child: MaterialApp(theme: nexioTheme(), home: const WidgetsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder.hitTestable());
        await tester.pumpAndSettle();
      }

      Future<void> waitFor(Finder finder) async {
        for (int i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
      }

      await tap(find.text('自定义'));
      await tap(find.byKey(const ValueKey('选择壁纸')));
      final clear = find.byKey(const ValueKey('清除壁纸'));
      await waitFor(clear);
      await tester.drag(find.byType(WidgetPreview), const Offset(0, 35));
      await tester.pumpAndSettle();
      await tap(find.text('应用'));
      await waitFor(find.byKey(const ValueKey('widget-gallery')));
      expect(find.byType(WidgetEditor), findsNothing);
      final settings = object(model.prefs['widget']);
      final style = WidgetKind.schedule.appearance(settings);
      expect(style.real('wallY').abs(), greaterThan(.1));
      expect(style.real('wallLuma'), greaterThan(128 / 255));
      expect(style.integer('theme'), 1);
      final name = style.str('image');
      expect(WidgetKind.pair.appearance(settings)['image'], isNull);
      final file = File('${dir.path}/$name');
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 688);
      expect(frame.image.height, 320);
      frame.image.dispose();
      codec.dispose();
      await tap(find.text('自定义'));
      await tap(clear);
      WidgetPreview editor() => tester.widget<WidgetPreview>(
        find.byWidgetPredicate((w) => w is WidgetPreview && w.editing),
      );
      expect(editor().style.integer('theme'), 0);
      await tap(find.text('取消'));
      expect(object(model.prefs['widget']), settings);
      expect(await file.exists(), isTrue);
      await tap(find.text('自定义'));
      await tap(find.byKey(const ValueKey('自定义')));
      await tap(find.text('深色模式'));
      await tap(find.text('应用'));
      await waitFor(find.byKey(const ValueKey('widget-gallery')));
      final dark = WidgetKind.schedule.appearance(
        object(model.prefs['widget']),
      );
      expect(dark.integer('theme'), 2);
      expect(dark.str('image'), name);
      await tap(find.text('自定义'));
      await tap(clear);
      expect(editor().style.integer('theme'), 2);
      await tap(find.text('取消'));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
