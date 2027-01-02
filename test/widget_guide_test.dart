import 'dart:async';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/widget_appearance.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/widget_editor.dart';
import 'package:xzitpocket/ui/widget_guide.dart';
import 'package:xzitpocket/ui/widgets.dart';
import 'support.dart';

class _Launcher extends Device {
  final calls = <int>[];
  final response = Completer<bool>();

  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    expect(method, 'addWidget');
    calls.add(args as int);
    return await response.future as T;
  }
}

Future<_Launcher> _setup(
  WidgetTester t,
  Widget child, {
  double scale = 1,
}) async {
  setup(t, const Size(320, 480));
  final device = _Launcher();
  final m = fixture(device: device);
  addTearDown(m.dispose);
  await show(
    t,
    m,
    Scaffold(body: Center(child: child)),
    scale: scale,
  );
  return device;
}

Future<_Launcher> _pin(WidgetTester t) =>
    _setup(t, const WidgetPinTile(WidgetKind.pair));

Future<void> press(WidgetTester t, String label) async {
  final b = find.text(label);
  await t.ensureVisible(b);
  await t.pumpAndSettle();
  await t.tap(b);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the add action carries its own glass as the label is pressed', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const WidgetsPage());
    await t.pumpAndSettle();
    final action = find.widgetWithText(NexioButton, '添加到桌面');
    final glass = find.descendant(of: action, matching: find.byType(SoftGlass));
    final label = find.text('添加到桌面');
    expect(glass, findsOneWidget);
    expect(t.widget<SoftGlass>(glass).control, GlassControl.action);
    expect(t.getRect(glass), t.getRect(action));
    final down = await t.startGesture(t.getCenter(label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    expect(t.getTopLeft(glass).dx, lessThan(t.getTopLeft(action).dx));
    expect(t.getCenter(glass).dx, closeTo(t.getCenter(label).dx, .1));
    expect(t.widget<SoftGlass>(glass).pressLight!.progress, greaterThan(.7));
    final fixed = t.getRect(action);
    await down.moveBy(const Offset(60, 12));
    await t.pump();
    expect(t.getCenter(glass).dx, greaterThan(fixed.center.dx));
    expect(t.getRect(action), fixed);
    await down.cancel();
    await t.pumpAndSettle();
    expect(t.getRect(glass), t.getRect(action));
    expect(t.widget<SoftGlass>(glass).pressLight, isNull);
    expect(find.text('完成'), findsNothing);
    await close(t);
  });

  testWidgets(
    'the guide shares the action backdrop only within its own route',
    (t) async {
      setup(t, const Size(800, 1024));
      final model = fixture();
      addTearDown(model.dispose);
      Iterable<BackdropKey> groups() => t
          .widgetList<SoftGlass>(find.byType(SoftGlass))
          .map((s) => s.backdropGroupKey)
          .whereType<BackdropKey>();
      await show(t, model, const WidgetsPage());
      await t.pumpAndSettle();
      final origin = groups().single;
      await press(t, '添加到桌面');
      expect(groups(), [origin, origin]);
      t.view.physicalSize = const Size(360, 780);
      await t.pumpAndSettle();
      expect(groups(), [origin, origin]);
      await press(t, '完成');
      expect(groups().single, same(origin));
      await close(t);
      await show(t, model, const WidgetsPage());
      await t.pumpAndSettle();
      expect(groups().single, isNot(same(origin)));
      await close(t);
    },
  );
  for (final (size, scale, padding) in [
    (const Size(320, 568), 1.7, const FakeViewPadding(top: 24, bottom: 48)),
    (const Size(780, 360), 1.35, const FakeViewPadding(top: 24, right: 48)),
  ]) {
    testWidgets(
      'the setup action stays above three-button navigation at $size',
      (t) async {
        setup(t, size);
        final model = fixture();
        addTearDown(model.dispose);
        t.view.padding = t.view.viewPadding = padding;
        await show(t, model, const WidgetsPage(), scale: scale);
        await t.pumpAndSettle();
        final action = find.text('添加到桌面').hitTestable();
        final pos = t.getRect(action);
        expect(pos.bottom, lessThan(size.height - padding.bottom));
        expect(pos.right, lessThan(size.width - padding.right));
        await t.dragFrom(const Offset(180, 135), const Offset(0, -250));
        await t.pumpAndSettle();
        expect(t.getRect(action), pos);
        await close(t);
      },
    );
  }

  for (final embedded in [false, true]) {
    testWidgets(
      'the gallery keeps its page when switching to default options (embedded $embedded)',
      (t) async {
        setup(t, embedded ? const Size(740, 1000) : const Size(390, 844));
        final model = fixture();
        addTearDown(model.dispose);
        await show(t, model, WidgetsPage(embedded: embedded));
        expect(find.text('今日课程一目了然'), findsOneWidget);
        expect(find.text('隐藏已结束课程'), findsNothing);
        await t.tap(find.byTooltip('今明课程'));
        await t.pumpAndSettle();
        expect(find.textContaining('明天 / '), findsOneWidget);
        final more = find.byTooltip('其他操作');
        await t.tap(more);
        await t.pumpAndSettle();
        expect(find.text('隐藏已结束课程'), findsOneWidget);
        expect(find.text('今日课程一目了然'), findsNothing);
        expect(find.textContaining('明天 / '), findsOneWidget);
        await t.tap(more);
        await t.pumpAndSettle();
        expect(find.text('隐藏已结束课程'), findsNothing);
        expect(find.text('今日课程一目了然'), findsOneWidget);
        await close(t);
      },
    );
  }

  testWidgets(
    'gallery search destinations can reveal default options directly',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const WidgetsPage(showOptions: true));
      expect(find.text('隐藏已结束课程'), findsOneWidget);
      expect(find.text('今日课程一目了然'), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'rotating a gallery keeps the selected preview and opens the matching editor',
    (t) async {
      setup(t, const Size(360, 780));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const WidgetsPage(), scale: 1.35);
      await t.tap(find.byTooltip('今明课程'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(780, 360);
      await t.pumpAndSettle();
      expect(find.textContaining('明天 / '), findsOneWidget);
      expect(find.text('添加到桌面').hitTestable(), findsOneWidget);
      await t.tap(find.text('自定义').hitTestable());
      await t.pumpAndSettle();
      expect(
        t.widget<WidgetEditor>(find.byType(WidgetEditor)).kind,
        WidgetKind.pair,
      );
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets('in a short window the setup action leaves Customize tappable', (
    t,
  ) async {
    setup(t, const Size(768, 352));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const WidgetsPage());
    expect(find.text('自定义').hitTestable(), findsOneWidget);
    final button = find.text('添加到桌面');
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    expect(t.getRect(button).overlaps(t.getRect(find.text('自定义'))), isFalse);
    await t.tap(button.hitTestable());
    await t.pumpAndSettle();
    expect(find.text('添加桌面小部件'), findsOneWidget);
    await press(t, '完成');
    await close(t);
  });

  for (final guide in WidgetGuide.values) {
    testWidgets(
      'the ${guide.name} guide fits large text and does not request a pin',
      (t) async {
        final device = await _setup(
          t,
          Builder(
            builder: (context) =>
                NexioButton('添加到桌面', onPressed: () => guide.open(context)),
          ),
          scale: 1.8,
        );
        await press(t, '添加到桌面');
        expect(find.text('添加桌面小部件'), findsOneWidget);
        expect(find.text(guide.steps), findsOneWidget);
        expect(find.text('直接添加'), findsNothing);
        await press(t, '完成');
        expect(device.calls, isEmpty);
        expect(find.text('添加桌面小部件'), findsNothing);
        await close(t);
      },
    );
  }
  testWidgets(
    'direct add passes the selected face once while the launcher is busy',
    (t) async {
      final device = await _pin(t);
      await press(t, '直接添加');
      await t.tap(find.text('直接添加'), warnIfMissed: false);
      expect(device.calls, [WidgetKind.pair.index]);
      device.response.complete(true);
      await t.pumpAndSettle();
      expect(find.text('添加桌面小部件'), findsNothing);
      await close(t);
    },
  );
  for (final unavailable in [true, false]) {
    testWidgets(
      'direct add falls back to the guide when the launcher ${unavailable ? "declines" : "throws"}',
      (t) async {
        final device = await _pin(t);
        await press(t, '直接添加');
        if (unavailable) {
          device.response.complete(false);
        } else {
          device.response.completeError(PlatformException(code: 'LAUNCHER'));
        }
        await t.pumpAndSettle();
        expect(find.text(WidgetGuide.android.steps), findsOneWidget);
        expect(find.textContaining('当前桌面不支持'), findsOneWidget);
        await press(t, '完成');
        expect(device.calls, hasLength(1));
        await close(t);
      },
    );
  }
  testWidgets('a delayed reply cannot show a guide on another screen', (
    t,
  ) async {
    final device = await _pin(t);
    await press(t, '直接添加');
    Navigator.of(t.element(find.text('直接添加'))).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('other')),
      ),
    );
    await t.pumpAndSettle();
    device.response.complete(false);
    await t.pumpAndSettle();
    expect(find.text('other'), findsOneWidget);
    expect(find.text('添加桌面小部件'), findsNothing);
    await close(t);
  });
}
