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
      await tap(find.text('取消'));
      expect(object(model.prefs['widget']), settings);
      expect(await file.exists(), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
