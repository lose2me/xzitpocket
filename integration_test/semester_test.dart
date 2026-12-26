import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/catalog.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/semester_preview.dart';

class _Documents extends Device {
  final exports = <Uint8List>[];
  final names = <String>[];

  @override
  Future<bool> exportFile(String file, Uint8List bytes) async {
    names.add(file);
    exports.add(bytes);
    return true;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'folder edit slide and fixed-size poster include the first and last classes',
    (t) async {
      await Strings.load();
      final documents = _Documents();
      final model = AppModel(device: documents, persistent: false);
      addTearDown(model.dispose);
      model.schedule.courses = [
        Course(
          name: '早读',
          day: 1,
          weeks: [1],
          custom: const Span(275, 334),
          color: 0xff00bb00,
        ),
        Course(
          name: '体育',
          day: 7,
          weeks: [2],
          first: 12,
          last: 12,
          color: 0xffff0000,
        ),
      ];
      model.library.folders.add('Other');
      Future<void> open(Widget child, double scale) async {
        await t.pumpWidget(
          ModelScope(
            model: model,
            child: Strings(
              index: 0,
              child: MaterialApp(
                theme: nexioTheme(),
                builder: (c, w) => MediaQuery(
                  data: MediaQuery.of(
                    c,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: w!,
                ),
                home: child,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await t.tap(finder.hitTestable());
        await t.pumpAndSettle();
      }

      await open(const CatalogPage(), 1);
      await tap(find.text('默认文件夹'));
      expect(find.text('默认课表').hitTestable(), findsNothing);
      await tap(find.text('默认文件夹'));
      await t.longPress(find.text('默认课表').hitTestable().first);
      await t.pumpAndSettle();
      final drag = await t.startGesture(t.getCenter(find.text('删除')));
      await drag.moveTo(t.getCenter(find.text('移动')));
      await t.pump();
      expect(find.text('移动到'), findsNothing);
      await drag.up();
      await t.pumpAndSettle();
      await tap(find.text('Other').last);
      expect(model.schedule.folder, 'Other');

      final save = find.byTooltip('保存为图片');
      await open(SemesterPreview(model.schedule), 1);
      await tap(save);
      await tap(find.text('取消'));
      expect(documents.exports, isEmpty);
      for (final scale in [1.0, 1.5]) {
        await open(SemesterPreview(model.schedule), scale);
        await tap(save);
        final before = documents.exports.length;
        await tap(find.text('确定'));
        for (int i = 0; i < 120 && documents.exports.length == before; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
        expect(documents.exports.length, before + 1);
        await t.pumpAndSettle();
      }
      expect(documents.names, ['默认课表.png', '默认课表.png']);
      final png = documents.exports.first;
      expect(
        listEquals(png, documents.exports.last),
        isTrue,
        reason: 'system text size changed poster pixels',
      );
      final header = ByteData.sublistView(png);
      expect(header.getUint32(16), 2160);
      expect(header.getUint32(20), greaterThan(2700));
      final codec = await ui.instantiateImageCodec(png, targetWidth: 720);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(image.dispose);
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      int channel(int x, int y, int c) =>
          bytes.getUint8((y * image.width + x) * 4 + c);
      expect(channel(50, 160, 1) - channel(50, 160, 0), greaterThan(10));
      final y = image.height - 40;
      expect(channel(680, y, 0) - channel(680, y, 1), greaterThan(10));
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
