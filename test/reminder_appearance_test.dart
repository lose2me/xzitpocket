import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/reminder_access.dart';
import 'package:xzitpocket/ui/reminder_appearance.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test(
    'the demo is independent, translated and keeps its phase across midnight',
    () {
      final start = DateTime(2026, 12, 31, 23, 58, 55);
      Json demo(Json settings) => reminderDemo(
        settings,
        start,
        (text) => text == '大学英语Ⅱ' ? 'College English II' : text,
      );
      final data = demo({
        'enabled': true,
        'live': true,
        'period': 1,
        'liveRight': 1,
      });
      expect(data['title'], 'College English II');
      expect(data['criticalText'], '博A201');
      expect(data['body'], '00:00 - 00:02 博A201');
      expect(data['inClass'], true);
      final trigger = data.integer('time');
      expect(data.integer('begins') - trigger, 70000);
      expect(data.integer('phaseStart'), data['begins']);
      expect(data.integer('progress') - trigger, 130000);
      expect(data.integer('end') - trigger, 190000);
      expect(demo({})['inClass'], false);
      expect(demo({'enabled': true, 'live': false})['inClass'], false);
      expect(demo({'enabled': true})['progress'], data['begins']);
    },
  );

  test(
    'live compact labels use visible characters, skip timers and fall back for an empty location',
    () {
      const family = '👨‍👩‍👦';
      expect(
        LiveSlot.course.criticalText('123456${family}7', 'room'),
        '123456$family',
      );
      expect(LiveSlot.countdown.criticalText('a', 'b'), isNull);
      expect(LiveSlot.location.criticalText('a', '   '), 'a');
      expect(LiveSlot.location.criticalText('a', 'R1'), 'R1');
      final slots = LiveAppearance({
        'compactRoom': true,
        'liveRight': -1,
        'islandInClass': 99,
      });
      expect(slots.android, LiveSlot.course);
      expect(slots.left, LiveSlot.location);
      expect(slots.right, LiveSlot.countdown);
      expect(slots.inClass, LiveSlot.countdown);
    },
  );

  test(
    'pre-class and class phases share labels, with no title prefix on the status chip',
    () {
      final model = fixture();
      addTearDown(model.dispose);
      final item = Course(
        name: '高等数学（上）',
        room: '第一教学楼205',
        day: 1,
        weeks: [1],
        first: 1,
        last: 2,
      );
      model.schedule.courses = [item];
      Json plan(int slot, int time, {bool activity = true}) => ReminderPlan(
        schedule: model.schedule,
        now: monday.at(time),
        settings: {
          'enabled': true,
          'scope': 3,
          'before': 20,
          'activity': activity,
          'perSection': true,
          'liveRight': slot,
          'islandRight': 2,
          'islandInClass': 1,
        },
        widget: const {},
      ).build(daysAhead: 3);
      final data = plan(0, 470);
      final alerts = objects(data['alarms']);
      expect(alerts.first['kind'], 'next');
      expect(alerts.first['begins'], monday.at(480).millisecondsSinceEpoch);
      expect(alerts[1]['title'], '第1节 高等数学');
      for (final alarm in alerts) {
        expect(alarm['criticalText'], '高等数学');
        expect(alarm['courseTitle'], '高等数学');
        expect(alarm['room'], '一教205');
      }
      expect(object(data['settings'])['islandRight'], 2);
      expect(object(data['settings'])['islandInClass'], 1);
      expect(
        objects(
          plan(1, 470)['alarms'],
        ).every((e) => e['criticalText'] == '一教205'),
        isTrue,
      );
      expect(
        objects(
          plan(2, 470)['alarms'],
        ).every((e) => !e.containsKey('criticalText')),
        isTrue,
      );
      for (final plan in [plan(0, 470, activity: false), plan(1, 480)]) {
        expect(objects(plan['alarms']).first['kind'], 'live');
      }
    },
  );

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<AppModel> open(
    WidgetTester t, {
    bool island = false,
    bool activity = true,
    bool superIsland = false,
    bool promoted = true,
    double scale = 1,
    bool empty = false,
    Size size = const Size(360, 780),
    double keyboard = 0,
    Json overrides = const {},
  }) async {
    setup(t, size);
    final model = fixture();
    addTearDown(model.dispose);
    if (empty) {
      model.schedule.courses.clear();
    }
    model.updateReminders(overrides);
    await show(
      t,
      model,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showReminderAppearance(
              context,
              status: {
                if (island) 'activity': true,
                if (activity && !island) 'androidApi': 36,
                'superIsland': superIsland,
                'promotion': promoted,
              },
            ),
            child: const Text('open'),
          ),
        ),
      ),
      scale: scale,
      keyboard: keyboard,
    );
    await tap(t, find.text('open'));
    return model;
  }

  testWidgets(
    'HyperOS exposes three styles, independent slots and the promotion hint',
    (t) async {
      final model = await open(t, superIsland: true, promoted: false);
      expect(find.text('未开启实况通知权限'), findsOneWidget);
      await tap(t, find.text('通知样式'));
      await tap(t, find.text('小米超级岛'));
      expect(find.text('未开启实况通知权限'), findsNothing);
      expect(find.text('超级岛左侧'), findsOneWidget);
      expect(find.text('超级岛右侧'), findsOneWidget);
      expect(find.text('全天候显示时无效'), findsOneWidget);
      await tap(t, find.text('超级岛右侧'));
      await tap(t, find.text('倒计时').hitTestable());
      await tap(t, find.text('息屏显示'));
      await tap(t, find.text('上课地点').hitTestable());
      final config = model.reminderSettings;
      expect(config['superIsland'], true);
      expect(config['islandRight'], 2);
      expect(config['islandAod'], 1);
      await tap(t, find.text('通知样式'));
      await tap(t, find.text('普通通知'));
      expect(model.reminderSettings['superIsland'], false);
      expect(find.text('超级岛左侧'), findsNothing);
      expect(find.text('实时动态右侧'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  test('a restored HyperOS choice falls back to the current system', () {
    const config = {'superIsland': true};
    for (final entry in <Json, NotificationStyle>{
      {'androidApi': 35}: NotificationStyle.plain,
      {'androidApi': 36}: NotificationStyle.live,
      {'androidApi': 36, 'superIsland': true}: NotificationStyle.xiaomi,
      {'activity': true}: NotificationStyle.apple,
      {}: NotificationStyle.plain,
    }.entries) {
      final current = NotificationStyle.read(entry.key, config);
      expect(current, entry.value);
      final choices = NotificationStyle.choices(entry.key);
      expect(choices.containsKey(current), isTrue);
      expect(
        choices.containsKey(NotificationStyle.xiaomi),
        entry.key.flag('superIsland'),
      );
    }
  });

  test('only the selected island sends its labels and slots with a repost', () {
    final model = fixture();
    addTearDown(model.dispose);
    ReminderPlan plan(bool active) => ReminderPlan(
      schedule: model.schedule,
      now: monday.at(490),
      widget: const {},
      settings: {
        'enabled': true,
        'superIsland': active,
        'islandRight': 2,
        'islandGlow': true,
        'islandAod': 1,
      },
    );
    final active = plan(true);
    final config = object(
      active.build(daysAhead: 3)['settings'],
    )['superIsland'];
    expect(config, containsPair('right', 2));
    expect(config, containsPair('aod', 1));
    expect(config, containsPair('glow', true));
    expect(config, containsPair('untilEnd', '距离下课'));
    expect(active.currentLive()!['superIsland'], config);
    expect(plan(false).currentLive()!.containsKey('superIsland'), isFalse);
  });

  testWidgets(
    'edit an exact override outside the location scope and restore it',
    (t) async {
      final model = await open(t);
      expect(find.text('查看精简预览'), findsNothing);
      await tap(t, find.text('精简范围'));
      await tap(t, find.text('精简地点'));
      expect(model.reminderSettings['scope'], 1);
      await tap(t, find.text('查看精简预览'));
      await tap(t, find.text('早读').last);
      await t.enterText(find.byType(TextFormField), 'Reading');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('Reading'), findsOneWidget);
      expect(model.reminderSettings['overrides'], {'早读': 'Reading'});
      expect(model.schedule.courses.last.name, '早读');
      await tap(t, find.text('Reading'));
      await t.enterText(find.byType(TextFormField), '');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(model.reminderSettings['overrides'], isEmpty);
      await tap(t, find.text('早读').last);
      await t.enterText(find.byType(TextFormField), 'AM');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(model.reminderSettings['overrides'], {'早读': 'AM'});
      await tap(t, find.text('查看精简预览'));
      await tap(t, find.text('恢复自动（1）'));
      await tap(t, find.text('确定'));
      expect(model.reminderSettings['overrides'], isEmpty);
      await tap(t, find.text('完成'));
      expect(find.text('精简预览'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'choose live style or plain without losing the configured slots',
    (t) async {
      final model = await open(t, island: true, size: const Size(1024, 768));
      await tap(t, find.text('灵动岛左侧'));
      await tap(t, find.text('倒计时').hitTestable());
      expect(model.reminderSettings['islandLeft'], 2);
      await tap(t, find.text('通知样式'));
      await tap(t, find.text('普通通知'));
      expect(model.reminderSettings['activity'], false);
      expect(find.text('灵动岛左侧'), findsNothing);
      await tap(t, find.text('通知样式'));
      await tap(t, find.text('灵动岛'));
      expect(model.reminderSettings['activity'], true);
      expect(model.reminderSettings['islandLeft'], 2);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'large type and keyboard in a small window keep the preview accessible',
    (t) async {
      await open(
        t,
        size: const Size(320, 540),
        scale: 1.75,
        keyboard: 200,
        activity: false,
        empty: true,
        overrides: {'scope': 3},
      );
      expect(find.text('通知样式'), findsNothing);
      await tap(t, find.text('查看精简预览'));
      expect(find.text('课表里还没有课程或地点'), findsOneWidget);
      await tap(t, find.text('完成'));
      expect(t.takeException(), isNull);
    },
  );
}
