import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/preferences.dart';
import 'support.dart';

class _Tasks extends Device {
  final actions = <Object?>[];
  final result = Completer<bool>();
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    expect(method, 'hideFromRecents');
    actions.add(args);
    if (args == null) return true as T;
    if (actions.length == 2) return await result.future as T;
    throw PlatformException(code: 'unavailable');
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.text(label).hitTestable());
    await t.pumpAndSettle();
  }

  testWidgets('only a selected Android Super Island exposes the glow', (
    t,
  ) async {
    setup(t, const Size(390, 850));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const Preferences(androidApi: 36));
    expect(find.text('小米超级岛光效'), findsNothing);
    m.updateReminders({'superIsland': true});
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('小米超级岛光效'));
    await tap(t, '小米超级岛光效');
    expect(m.reminderSettings['islandGlow'], true);
    await show(t, m, const Preferences());
    expect(find.text('小米超级岛光效'), findsNothing);
    await close(t);
  });

  testWidgets(
    'theme previews honor system brightness until the alternate is selected',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture()..prefs['theme'] = 0;
      addTearDown(m.dispose);
      final dispatcher = t.binding.platformDispatcher;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      await show(t, m, const Preferences());
      await tap(t, '浅色模式');
      expect(m.prefs['theme'], 0);
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pumpAndSettle();
      await tap(t, '深色模式');
      expect(m.prefs['theme'], 0);
      await tap(t, '浅色模式');
      expect(m.prefs['theme'], 1);
      await tap(t, '深色模式');
      expect(m.prefs['theme'], 2);
      await tap(t, '自动切换深色模式');
      expect(m.prefs['theme'], 0);
      await tap(t, '自动切换深色模式');
      expect(m.prefs['theme'], 1);
      await close(t);
    },
  );

  testWidgets(
    'scrolled header uses chosen blur and suppresses it on opaque material',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const Preferences());
      expect(find.byType(AppProgressiveBlur), findsNothing);
      await t.drag(find.text('自动切换深色模式'), const Offset(0, -190));
      await t.pumpAndSettle();
      ProgressiveBlur visibleBlur() => t.widget(find.byType(ProgressiveBlur));
      expect(visibleBlur().style, ProgressiveBlurStyle.radial);
      await tap(t, '渐进模糊样式');
      await tap(t, 'COUI 样式');
      expect(m.prefs['couiBlur'], isTrue);
      expect(visibleBlur().style, ProgressiveBlurStyle.coui);
      await tap(t, '应用材质效果');
      expect(find.text('液态玻璃'), findsOneWidget);
      await tap(t, '液态玻璃');
      expect(m.prefs['material'], 3);
      expect(visibleBlur().style, ProgressiveBlurStyle.coui);
      await tap(t, '应用材质效果');
      await tap(t, '无材质');
      expect(m.prefs['material'], 2);
      expect(find.text('无材质档下不可用'), findsOneWidget);
      expect(find.byType(ProgressiveBlur), findsNothing);
      expect(find.text('渐进模糊样式').hitTestable(), findsNothing);
      await t.tapAt(t.getCenter(find.text('渐进模糊样式')));
      await t.pumpAndSettle();
      expect(find.text('默认样式'), findsNothing);
      await tap(t, '应用材质效果');
      await tap(t, '清透磨砂');
      expect(m.prefs['material'], 1);
      expect(visibleBlur().style, ProgressiveBlurStyle.coui);
      await tap(t, '应用材质效果');
      await tap(t, '柔光玻璃');
      expect(m.prefs['material'], 0);
      await close(t);
    },
  );

  testWidgets(
    'recents change waits for the task manager and never travels with backups',
    (t) async {
      final tasks = _Tasks();
      final m = AppModel(persistent: false, device: tasks);
      addTearDown(m.dispose);
      await show(t, m, const Scaffold(body: RecentsTile()));
      ToggleTile tile() => t.widget(find.byType(ToggleTile));
      expect(tile().value, isTrue);
      await t.tap(find.text('隐藏后台'));
      await t.pump();
      expect(tile().enabled, isFalse);
      expect(tile().value, isTrue);
      tasks.result.complete(false);
      await t.pumpAndSettle();
      expect(tile().value, isFalse);
      await tap(t, '隐藏后台');
      expect(find.text('未能更改最近任务卡片的显示状态'), findsOneWidget);
      expect(tile().enabled, isTrue);
      expect(tile().value, isFalse);
      expect(tasks.actions, [null, false, true]);
      expect(m.prefs, isEmpty);
      await close(t);
    },
  );
}
