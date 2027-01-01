import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/catalog.dart';
import 'package:xzitpocket/ui/edit_sheet.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/widgets.dart';
import 'support.dart';

class _Feedback extends Device {
  final effects = <Haptic>[];

  @override
  Future<void> haptic(Haptic effect) async => effects.add(effect);

  @override
  Future<T?> call<T>(String method, [Object? args]) async => null;
}

void main() {
  for (final enabled in [true, false]) {
    testWidgets(
      'a folder selection and its edit action give distinct feedback (haptics = $enabled)',
      (t) async {
        setup(t, const Size(360, 780));
        final device = _Feedback();
        final m = fixture(device: device)..prefs['haptic'] = enabled;
        addTearDown(m.dispose);
        m.library.folders.add('Archive');
        await show(t, m, const CatalogPage());
        final folder = find.text('Archive');
        await t.tap(folder);
        await t.pumpAndSettle();
        await t.longPress(folder);
        await t.pumpAndSettle();
        await t.tap(find.text('编辑'));
        await t.pumpAndSettle();
        expect(find.byType(TextFormField), findsOneWidget);
        expect(
          device.effects,
          enabled
              ? [Haptic.keyboard, Haptic.longPress, Haptic.keyboard]
              : isEmpty,
        );
        await close(t);
      },
    );
    testWidgets(
      'switch and row give the same single response (haptics = $enabled)',
      (t) async {
        setup(t, const Size(390, 844));
        final m = fixture()..prefs['haptic'] = enabled;
        addTearDown(m.dispose);
        final calls = <Object?>[];
        final binary = t.binding.defaultBinaryMessenger;
        binary.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments);
          }
          return null;
        });
        addTearDown(
          () => binary.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        var value = false;
        await show(
          t,
          m,
          Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => Column(
                children: [
                  ToggleTile('反馈测试', value, (v) => update(() => value = v)),
                  ToggleTile(
                    '禁用',
                    false,
                    (_) => fail('disabled'),
                    enabled: false,
                  ),
                ],
              ),
            ),
          ),
        );
        await t.tap(find.text('反馈测试'));
        await t.pumpAndSettle();
        expect(value, isTrue);
        final expected = enabled
            ? ['HapticFeedbackType.selectionClick']
            : <String>[];
        expect(calls, expected);
        calls.clear();
        await t.tap(find.byType(MiuixSwitch).first);
        await t.pumpAndSettle();
        expect(value, isFalse);
        expect(calls, expected);
        calls.clear();
        await t.tap(find.text('禁用'), warnIfMissed: false);
        await t.pumpAndSettle();
        expect(calls, isEmpty);
        await close(t);
      },
    );

    testWidgets(
      'only committed actions vibrate in widget instructions (haptics = $enabled)',
      (t) async {
        setup(t, const Size(390, 844));
        final device = _Feedback();
        final m = fixture(device: device)..prefs['haptic'] = enabled;
        addTearDown(m.dispose);
        await show(t, m, const WidgetsPage());
        await t.pumpAndSettle();
        final open = find.text('添加到桌面');
        final gesture = await t.startGesture(t.getCenter(open));
        await t.pump();
        expect(device.effects, isEmpty);
        await gesture.cancel();
        await t.pumpAndSettle();
        expect(device.effects, isEmpty);
        await t.tap(open);
        await t.pumpAndSettle();
        expect(device.effects, enabled ? [Haptic.tap] : isEmpty);
        await t.tap(find.text('完成'));
        await t.pumpAndSettle();
        expect(
          device.effects,
          enabled ? [Haptic.tap, Haptic.confirm] : isEmpty,
        );
        await close(t);
      },
    );

    testWidgets(
      'return to the current day gives exactly one confirmation (haptics = $enabled)',
      (t) async {
        setup(t, const Size(360, 780));
        final device = _Feedback();
        final m = fixture(device: device)
          ..prefs['haptic'] = enabled
          ..prefs['tab'] = 0;
        addTearDown(m.dispose);
        await show(t, m, const Home());
        await t.pumpAndSettle();
        expect(device.effects, isEmpty);
        await t.dragFrom(const Offset(310, 525), const Offset(-290, 0));
        await finishDaySwipe(t);
        expect(find.text('12月22日 周二'), findsOneWidget);
        device.effects.clear();
        await t.tap(find.text('今'));
        await finishDaySwipe(t);
        expect(device.effects, enabled ? [Haptic.confirm] : isEmpty);
        await close(t);
      },
    );
  }

  testWidgets(
    'edit and dialog actions read the setting when the user commits',
    (t) async {
      setup(t, const Size(390, 844));
      final device = _Feedback();
      final m = fixture(device: device);
      addTearDown(m.dispose);
      var commits = 0;
      await show(
        t,
        m,
        Scaffold(
          body: EditSheet(
            '编辑',
            onSave: () => commits++,
            child: SheetActions(null, onCancel: () => commits++),
          ),
        ),
      );
      await t.tap(find.text('确定'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(device.effects, isEmpty);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(device.effects, [Haptic.confirm]);
      m.prefs['haptic'] = false;
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      expect(commits, 2);
      expect(device.effects, [Haptic.confirm]);
      await close(t);
    },
  );
}
