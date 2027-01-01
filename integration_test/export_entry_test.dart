import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/transfer.dart';
import 'package:xzitpocket/ui/widgets.dart';

/// Keep the device's launcher and paired accessories untouched.
class _Device extends Device {
  final requests = <String>[];

  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    requests.add(method);
    if (method == 'watchDiscover') {
      throw PlatformException(code: 'WATCH', message: '需要蓝牙权限才能搜索手表');
    }
    if (method == 'addWidget') return false as T;
    return null;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<_Device> showPage(WidgetTester tester, Widget page) async {
    await Strings.load();
    final device = _Device();
    final model = AppModel(device: device, persistent: false);
    addTearDown(model.dispose);
    await tester.pumpWidget(
      ModelScope(
        model: model,
        child: Strings(
          index: 0,
          child: MaterialApp(theme: nexioTheme(), home: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return device;
  }

  testWidgets('home screen instructions match this operating system', (
    tester,
  ) async {
    final device = await showPage(tester, const WidgetsPage());
    await tester.ensureVisible(find.text('添加到桌面'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加到桌面').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('添加桌面小部件'), findsOneWidget);
    final expected = Device.harmony
        ? '服务卡片'
        : Device.ios
        ? '添加小组件'
        : '安卓小部件';
    expect(find.textContaining(expected), findsOneWidget);
    expect(device.requests, isNot(contains('addWidget')));
    expect(find.text('直接添加').hitTestable(), findsNothing);
    await tester.tap(find.text('完成').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('添加桌面小部件'), findsNothing);
    if (Device.android) {
      await tester.tap(find.byTooltip('其他操作').hitTestable());
      await tester.pumpAndSettle();
      final add = find.text('直接添加');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add.hitTestable());
      await tester.pumpAndSettle();
      expect(device.requests.where((m) => m == 'addWidget'), hasLength(1));
      expect(find.textContaining('当前桌面不支持'), findsOneWidget);
      await tester.tap(find.text('完成').hitTestable());
      await tester.pumpAndSettle();
    }
  });

  if (Device.android) {
    testWidgets('Android watch export opens discovery over the export tab', (
      tester,
    ) async {
      final device = await showPage(
        tester,
        const TransferPage(exportFirst: true),
      );
      final tile = find.text('导出到安卓手表');
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile.hitTestable());
      await tester.pumpAndSettle();
      expect(device.requests.where((m) => m == 'watchDiscover'), hasLength(1));
      expect(find.text('需要蓝牙权限才能搜索手表'), findsOneWidget);
      await tester.tap(find.text('重新搜索'));
      await tester.pumpAndSettle();
      expect(device.requests.where((m) => m == 'watchDiscover'), hasLength(2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('重新搜索'), findsNothing);
      expect(tile.hitTestable(), findsOneWidget);
    });
  }
}
