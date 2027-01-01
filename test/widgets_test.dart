import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/widgets.dart';
import 'support.dart';

class _Card extends Device {
  _Card([this.route = 'tomorrow']);
  final String route;
  Future<dynamic> Function(MethodCall)? native;

  @override
  void onEvent(Future<dynamic> Function(MethodCall)? handler) =>
      native = handler;

  @override
  Future<T?> call<T>(String method, [Object? args]) async =>
      method == 'initialPage' ? route as T : null;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  testWidgets(
    'the evening date advances after the last event, respects a manual return, and rolls over at midnight',
    (t) async {
      setup(t, const Size(390, 844));
      final app = fixture();
      addTearDown(app.dispose);
      var now = monday.at(1279);
      final model = AppModel(
        clock: () => now,
        persistent: false,
        data: app.library,
        preferences: {
          ...app.prefs,
          'tab': 0,
          'reminders': {'enabled': true, 'tomorrow': true, 'summary': 1260},
        },
      );
      addTearDown(model.dispose);
      model.library.agenda.add(
        Agenda(title: '晚自习', date: monday.date, span: const Span(1190, 1280)),
      );
      await show(t, model, const Home());
      expect(find.text('12月21日 周一'), findsOneWidget);
      now = monday.at(1280);
      await t.pump(const Duration(minutes: 1));
      await finishDaySwipe(t);
      expect(find.text('12月22日 周二'), findsOneWidget);
      expect(find.text('早读'), findsWidgets);
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      now = monday.at(1300);
      await t.pump(const Duration(minutes: 1));
      await t.pumpAndSettle();
      expect(find.text('12月21日 周一'), findsOneWidget);
      await close(t);
      await show(t, model, const Home());
      expect(find.text('12月22日 周二'), findsOneWidget);
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      expect(find.text('12月21日 周一'), findsOneWidget);
      now = monday.addDays(1);
      await t.pump(const Duration(minutes: 1));
      await finishDaySwipe(t);
      expect(find.text('12月22日 周二'), findsOneWidget);
      await close(t);
    },
  );

  test(
    'a midnight summary does not skip the entire day and an overnight agenda delays tomorrow',
    () {
      final model = fixture();
      addTearDown(model.dispose);
      final reminders = <String, dynamic>{
        'enabled': true,
        'tomorrow': true,
        'summary': 0,
      };
      model.prefs['reminders'] = reminders;
      expect(model.preferredDay(monday.at(1420)), monday.date);
      reminders['summary'] = 1260;
      expect(model.preferredDay(monday.at(1420)), monday.addDays(1));
      model.library.agenda.add(
        Agenda(title: '夜班', date: monday.date, span: const Span(1400, 1470)),
      );
      expect(model.preferredDay(monday.at(1420)), monday.date);
      reminders['summary'] = 10;
      final tomorrow = monday.addDays(1);
      expect(model.preferredDay(tomorrow.at(18)), tomorrow);
      expect(model.preferredDay(tomorrow.at(600)), tomorrow.addDays(1));
    },
  );

  testWidgets(
    'tomorrow widget reveals the first morning class after an overnight event',
    (t) async {
      setup(t, const Size(360, 780));
      final app = fixture();
      addTearDown(app.dispose);
      app.style['dayTimeline'] = true;
      app.library.agenda.add(
        Agenda(
          title: 'Overnight',
          date: monday.date,
          span: const Span(1350, 1490),
        ),
      );
      final card = _Card();
      final model = AppModel(
        device: card,
        data: app.library,
        preferences: app.prefs,
        clock: app.clock,
      );
      addTearDown(model.dispose);
      await show(t, model, const Home());
      await finishDaySwipe(t);
      final ruler = find.text('07:00');
      void verify() {
        expect(find.text('12月22日 周二'), findsOneWidget);
        final bounds = t.getRect(find.byKey(const ValueKey('day-timeline')));
        expect(bounds.contains(t.getCenter(ruler)), isTrue);
      }

      verify();
      await card.native!(const MethodCall('openPage', 'today'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(690, 336);
      await t.pumpAndSettle();
      await card.native!(const MethodCall('openPage', 'tomorrow'));
      await finishDaySwipe(t);
      verify();
      await close(t);
    },
  );

  testWidgets('each side opens its own date on cold and warm launch', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final app = fixture();
    final card = _Card();
    final model = AppModel(
      device: card,
      data: app.library,
      preferences: app.prefs,
      clock: app.clock,
    );
    addTearDown(model.dispose);
    addTearDown(app.dispose);
    await show(t, model, const Home());
    await finishDaySwipe(t);
    expect(find.text('12月22日 周二'), findsOneWidget);
    await card.native!(const MethodCall('openPage', 'today'));
    await t.pumpAndSettle();
    expect(find.text('12月21日 周一'), findsOneWidget);
    await card.native!(const MethodCall('openPage', 'tomorrow'));
    await finishDaySwipe(t);
    expect(find.text('12月22日 周二'), findsOneWidget);
    await card.native!(const MethodCall('openPage', 'settings'));
    await finishDaySwipe(t);
    expect(find.text('12月22日 周二'), findsOneWidget);
    await t.tap(find.text('今日'));
    await t.pumpAndSettle();
    expect(find.text('12月21日 周一'), findsOneWidget);
    await close(t);
    expect(card.native, isNull);
  });

  testWidgets(
    'Sunday summary opens the actual teaching week on cold and warm launch (#31)',
    (t) async {
      setup(t, const Size(360, 780));
      final data = fixture();
      addTearDown(data.dispose);
      final card = _Card('week/2026-12-28');
      final m = AppModel(
        device: card,
        data: data.library,
        preferences: data.prefs,
        clock: () => monday.addDays(6),
      );
      addTearDown(m.dispose);
      expect(m.currentWeek, 1);
      await show(t, m, const Home());
      await t.pumpAndSettle();
      expect(find.text('第2周'), findsOneWidget);
      await card.native!(const MethodCall('openPage', 'day/2027-01-01'));
      await finishDaySwipe(t);
      expect(find.text('1月1日 周五'), findsOneWidget);
      for (final invalid in [
        'week/2026-02-30',
        'day/2026-12-29/a',
        'prefs',
        29,
      ]) {
        await card.native!(MethodCall('openPage', invalid));
      }
      await finishDaySwipe(t);
      expect(find.text('1月1日 周五'), findsOneWidget);
      await card.native!(const MethodCall('openPage', 'week/2026-12-21'));
      await t.pumpAndSettle();
      expect(find.text('第1周'), findsOneWidget);
      await card.native!(const MethodCall('openPage', 'week/2027-01-04'));
      await t.pumpAndSettle();
      expect(find.text('第3周'), findsOneWidget);
      await close(t);
    },
  );
  testWidgets(
    'intro samples never disclose the active timetable or roll over with real reminders',
    (t) async {
      setup(t, const Size(390, 844));
      final app = fixture();
      addTearDown(app.dispose);
      app.prefs['reminders'] = {
        'enabled': true,
        'tomorrow': true,
        'summary': 480,
      };
      await show(t, app, const WidgetsPage());
      expect(find.text('今天 / 周五'), findsOneWidget);
      expect(find.text('第1-2节｜A301｜张老师'), findsOneWidget);
      expect(find.text('25分钟结束'), findsOneWidget);
      await t.tap(find.byTooltip('今明课程'));
      await t.pumpAndSettle();
      expect(find.text('明天 / 周六'), findsOneWidget);
      expect(find.text('早读'), findsNothing);
      expect(find.text('10:00-11:35'), findsOneWidget);
      await t.tap(find.byTooltip('小尺寸'));
      await t.pumpAndSettle();
      expect(find.text('09:55-11:30'), findsOneWidget);
      expect(find.text('大学物理'), findsOneWidget);
      await t.pump(const Duration(minutes: 1));
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('期中考试'), findsNothing);
      expect(app.schedule.courses, hasLength(3));
      await close(t);
    },
  );

  testWidgets(
    'zero opacity survives preferences, preview and widget payload (#41)',
    (tester) async {
      setup(tester, const Size(390, 844));
      final model = fixture();
      await show(tester, model, const WidgetsPage());
      await tester.tap(find.byTooltip('其他操作'));
      await tester.pumpAndSettle();
      final body = find.byType(CustomScrollView);
      await tester.drag(body, const Offset(0, -680));
      await tester.pumpAndSettle();
      final slider = find.byType(Slider).last;
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      final control = tester.widget<Slider>(slider);
      expect(control.min, 0);
      expect(control.value, 1);
      await tester.drag(slider, const Offset(-420, 0));
      await tester.pumpAndSettle();
      final data = object(model.prefs['widget']);
      expect(data['opacity'], 0);
      expect(find.text('0%'), findsOneWidget);
      await tester.drag(body, const Offset(0, 720));
      await tester.pumpAndSettle();
      final rendered = tester.widgetList<NexioCard>(find.byType(NexioCard));
      expect(rendered.any((e) => e.color?.a == 0), isTrue);
      final payload = ReminderPlan(
        schedule: model.schedule,
        settings: {},
        widget: data,
        now: model.clock(),
      ).build(daysAhead: 2);
      expect(object(payload['widget'])['opacity'], 0);
      expect(objects(payload['events']), isNotEmpty);
      await close(tester);
      model.dispose();
    },
  );
}
