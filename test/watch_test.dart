import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart'
    show MethodCall, PlatformException, StandardMethodCodec;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/watch.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/plans.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/kit.dart'
    show Builder, Center, NexioButton, Offset, Scaffold, Size;
import 'package:xzitpocket/ui/watch.dart';
import 'support.dart';

class _Watch extends Device {
  final actions = <String>[];
  final effects = <Haptic>[];
  @override
  Future<void> haptic(Haptic effect) async => effects.add(effect);
  final bands = <bool>[];
  Uint8List? payload;
  Completer<bool>? submission;
  Future<List<Json>>? scan;
  Future<Json>? ack;
  String? selected;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    actions.add(method);
    bands.add(object(args)['band'] == true);
    if (method == 'watchDiscover') {
      if (scan != null) return (await scan!) as T;
      return [
            {'name': 'Nexio Demo', 'id': 'target'},
          ]
          as T;
    }
    if (method == 'watchCancel') submission?.complete(false);
    if (method == 'watchSend') {
      selected = object(args).str('id');
      payload = object(args)['data'] as Uint8List;
      if (bands.last) {
        expect(selected, 'target');
        return (submission == null ? true : await submission!.future) as T;
      }
      if (ack != null) return (await ack!) as T;
      return {'bytes': payload!.length, 'mtu': 517, 'packets': 2} as T;
    }
    return null;
  }
}

void main() {
  final today = monday.date;
  final c = Course(
    name: '数学 🎒',
    day: 1,
    weeks: [1, 3],
    teacher: '教师',
    room: '一教 201',
    note: '不应导出',
    weekNotes: {1: '不应导出'},
  );
  Json parse(WatchPacket p) => object(jsonDecode(utf8.decode(p.bytes)));
  test(
    'v4.1 export carries pre-class minutes, custom time, priority and work swaps',
    () {
      final fri = today.addDays(4);
      final data = Schedule(
        start: today,
        name: '秋季',
        courses: [
          c,
          Course(
            name: '晚课',
            day: 1,
            weeks: [1],
            custom: const Span(1380, 1470),
          ),
        ],
        holidays: [
          Holiday(fri, fri, '公共假期', custom: false),
          Holiday(
            fri,
            fri,
            '补课',
            follow: today,
            additional: {'private': '不应导出'},
          ),
          Holiday(today.addDays(600), today.addDays(606), '窗口外'),
        ],
      );
      final packet = WatchPacket.build((data, monday, 35));
      final raw = parse(packet);
      expect(raw['protocol'], 'nexio.schedule');
      expect(raw['version'], 4.1);
      expect(raw['settings']['pre_class_reminder_minutes'], 35);
      expect(raw['times']['morning']['1'], '08:00-08:45');
      expect(raw['courses'][1]['customEndTime'], '00:30');
      expect(raw['courses'][0]['selectedWeeks'], [1, 3]);
      expect(utf8.decode(packet.bytes), isNot(contains('不应导出')));
      expect(raw['holidays'], hasLength(1));
      final swap = objects(
        raw['overrides'],
      ).singleWhere((day) => day['date'] == fri.iso);
      expect(swap['courses'][0]['name'], c.name);
      expect(swap['weekday'], 1);
      expect(swap['workswap'], true);
      expect(packet.omitted, 0);
      data.options['holidays'] = false;
      expect(parse(WatchPacket.build((data, monday, 0)))['holidays'], isEmpty);
    },
  );
  test(
    'a seasonal change freezes only the affected override at its local lesson time',
    () {
      final newYear = DateTime(2027, 1, 1);
      final s = Schedule(
        start: today,
        courses: [c],
        holidays: [Holiday(newYear, newYear, '补课', follow: today)],
      );
      s.routine = s.routine.withPlans([
        {'effectiveMonth': 1, 'effectiveDay': 1, 'morningStartHour': 7},
        {'effectiveMonth': 11, 'effectiveDay': 1, 'morningStartHour': 8},
      ]);
      final raw = parse(WatchPacket.build((s, monday, 15)));
      expect(raw['courses'][0]['isCustomTime'], false);
      expect(raw['overrides'][1]['courses'][0]['customStartTime'], '07:00');
    },
  );
  test(
    'custom weekday does not leak across the watch base and nearby weeks',
    () {
      final s = Schedule(
        start: today,
        courses: [
          c,
          Course(name: '物理', day: 2, weeks: [1, 2, 3]),
          Course(name: '自习', day: 1, weeks: [2], custom: const Span(670, 680)),
        ],
      );
      s.routine.setDay(1, {'morning_1': '07:30-08:15'});
      final raw = parse(WatchPacket.build((s, monday, 10)));
      expect(raw['times']['morning']['1'], '08:00-08:45');
      final explicit = objects(raw['overrides']);
      expect(explicit.map((e) => e.str('date')), [
        today.iso,
        today.addDays(14).iso,
      ]);
      for (final item in explicit) {
        final course = objects(item['courses']).single;
        expect(course['customStartTime'], '07:30');
        expect(course['customEndTime'], '08:15');
        expect(course['isCustomTime'], true);
      }
    },
  );
  test(
    'reorganized teaching weeks remove stale classes and include actual dates',
    () {
      final s = Schedule(
        start: today,
        courses: [c],
        rules: [const WeekRule(1, 3, 3)],
      );
      final raw = parse(WatchPacket.build((s, monday, 10)));
      final byDate = {
        for (final day in objects(raw['overrides'])) day['date']: day,
      };
      expect(byDate[today.addDays(14).iso]!['courses'], isEmpty);
      final moved = byDate[today.addDays(28).iso]!;
      expect(moved['week'], 3);
      expect(objects(moved['courses']).single['name'], c.name);
    },
  );
  test(
    'v4.1 seasonal times are explicit on regular dates after the season changes',
    () {
      final s = Schedule(start: today, courses: [c]);
      s.routine = s.routine.withPlans([
        {'effectiveMonth': 1, 'effectiveDay': 1, 'morningStartHour': 7},
        {'effectiveMonth': 11, 'effectiveDay': 1, 'morningStartHour': 8},
      ]);
      final raw = parse(WatchPacket.build((s, monday, 0)));
      final changed = objects(
        raw['overrides'],
      ).singleWhere((d) => d['date'] == today.addDays(14).iso);
      final item = objects(changed['courses']).single;
      expect(item['customStartTime'], '07:00');
      expect(item['customEndTime'], '07:45');
    },
  );
  test(
    'UTF-8 budget trims only overrides, retaining all base courses (#99)',
    () {
      final s = Schedule(
        start: today,
        courses: [
          for (int i = 0; i < 35; i++)
            Course(name: '高等数学公共选修与研究课程 $i', day: 1, weeks: [1, 3]),
        ],
        holidays: [
          for (int i = 1; i < 60; i++)
            Holiday(today.addDays(i), today.addDays(i), '调休', follow: today),
        ],
      );
      final p = WatchPacket.build((s, monday, 20));
      expect(p.bytes.length, lessThanOrEqualTo(WatchPacket.budget));
      expect(p.omitted, greaterThan(0));
      expect(parse(p)['courses'], hasLength(35));
      expect(parse(p)['holidays'], hasLength(59));
      expect(parse(p)['overrides'].first['date'], today.iso);
    },
  );
  testWidgets(
    'Mi Fitness uses the same explicit selection but never claims a watch acknowledgment',
    (t) async {
      setup(t, const Size(320, 590));
      final device = _Watch();
      final m = AppModel(
        device: device,
        persistent: false,
        clock: () => monday,
      );
      m.schedule.courses.add(c);
      await show(t, m, WatchPage(m.schedule, band: true));
      expect(device.actions, isEmpty);
      await t.tap(find.text('查找手环'));
      await t.pumpAndSettle();
      await t.tap(find.text('Nexio Demo'));
      await t.pumpAndSettle();
      await t.tap(find.text('取消').hitTestable());
      await t.pumpAndSettle();
      expect(device.actions, ['watchDiscover']);
      await t.tap(find.text('Nexio Demo'));
      await t.pumpAndSettle();
      await t.tap(find.text('发送'));
      await t.pumpAndSettle();
      expect(device.actions, ['watchDiscover', 'watchSend']);
      expect(utf8.decode(device.payload!), contains(c.title));
      expect(find.textContaining('已提交给小米运动健康'), findsOneWidget);
      expect(find.textContaining('手表已确认'), findsNothing);
      await close(t);
      expect(device.bands, everyElement(true));
      m.dispose();
    },
  );
  testWidgets(
    '#146 selected schedule, progress and cancellation do not leak across exports',
    (t) async {
      setup(t, const Size(390, 820));
      final device = _Watch()..submission = Completer<bool>();
      final m = AppModel(
        device: device,
        persistent: false,
        clock: () => monday,
      );
      addTearDown(m.dispose);
      m.schedule.courses.add(Course(name: '当前班', day: 1, weeks: [1]));
      final friday = today.addDays(4);
      m.schedule.holidays.add(Holiday(friday, friday, '当前假期'));
      final other = Schedule(
        start: today,
        name: '周末班',
        courses: [c],
        holidays: [Holiday(friday, friday, '补周一', follow: today)],
      );
      m.library.schedules.add(other);
      await show(t, m, WatchPage(other, band: true));
      await t.tap(find.text('查找手环'));
      await t.pumpAndSettle();
      await t.tap(find.text('Nexio Demo'));
      await t.pumpAndSettle();
      await t.tap(find.text('发送'));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      final raw = object(jsonDecode(utf8.decode(device.payload!)));
      expect(raw['schedule_name'], '周末班');
      expect(objects(raw['courses']).single['name'], c.name);
      final moved = objects(
        raw['overrides'],
      ).singleWhere((day) => day['date'] == friday.iso);
      expect(moved['courses'][0]['name'], c.name);
      expect(utf8.decode(device.payload!), isNot(contains('当前')));
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'live.xuda.xzitpocket/band',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('progress', [2, 5]),
        ),
        null,
      );
      await t.pump();
      expect(find.text('已发送 2/5 片（40%）'), findsOneWidget);
      await t.tap(find.text('取消').hitTestable());
      await t.pumpAndSettle();
      expect(find.textContaining('已提交'), findsNothing);
      expect(find.textContaining('2/5'), findsNothing);
      expect(find.text('查找手环'), findsOneWidget);
      expect(device.actions, ['watchDiscover', 'watchSend', 'watchCancel']);
      await close(t);
    },
  );

  Future<void> openSheet(
    WidgetTester t,
    _Watch device, {
    Size size = const Size(320, 590),
    double scale = 1,
  }) async {
    setup(t, size);
    final m = AppModel(device: device, persistent: false, clock: () => monday);
    addTearDown(m.dispose);
    m.schedule.courses.add(c);
    await show(
      t,
      m,
      Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => NexioButton(
              '导出',
              onPressed: () => showWatchSheet(context, m.schedule),
            ),
          ),
        ),
      ),
      scale: scale,
    );
    expect(device.actions, isEmpty);
    await t.tap(find.text('导出'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(device.actions, ['watchDiscover']);
    expect(find.text('导出到安卓手表'), findsOneWidget);
  }

  const first = '02:11:22:33:44:55';
  const second = '02:11:22:33:44:56';
  final targets = <Json>[
    {'name': 'Nexio Demo', 'id': first},
    {'name': 'Nexio Demo', 'id': second},
  ];

  testWidgets(
    'scan on opening, confirm a watch by address and allow a resend after scanning again',
    (t) async {
      final device = _Watch()..scan = Future.value(targets);
      await openSheet(t, device);
      await t.pumpAndSettle();
      expect(find.text('Nexio Demo'), findsNWidgets(2));
      expect(device.effects, isEmpty);
      await t.tap(find.text(second));
      await t.pumpAndSettle();
      expect(device.payload, isNull);
      expect(find.textContaining('($second)'), findsOneWidget);
      await t.tap(find.text('取消').hitTestable());
      await t.pumpAndSettle();
      expect(device.payload, isNull);
      expect(device.effects, [Haptic.tap, Haptic.confirm]);
      device.effects.clear();
      await t.tap(find.text(second));
      await t.pumpAndSettle();
      await t.tap(find.text('发送').hitTestable().last);
      await t.pumpAndSettle();
      expect(device.actions, ['watchDiscover', 'watchSend']);
      expect(device.selected, second);
      expect(utf8.decode(device.payload!), contains(c.title));
      expect(find.text('已发送'), findsOneWidget);
      await t.ensureVisible(find.text(second));
      await t.pumpAndSettle();
      expect(
        t.getCenter(find.text(second)).dy,
        lessThan(t.getTopLeft(find.text('重新搜索')).dy),
      );
      await t.tap(find.text(second), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.textContaining('($second)'), findsNothing);
      expect(device.actions, ['watchDiscover', 'watchSend']);
      expect(device.effects, [Haptic.tap, Haptic.confirm]);
      device.effects.clear();
      device.scan = Future.value(targets.reversed.toList());
      await t.tap(find.text('重新搜索'));
      await t.pumpAndSettle();
      expect(device.actions.last, 'watchDiscover');
      expect(find.text('已发送'), findsNothing);
      expect(device.effects, [Haptic.tap]);
      await t.tap(find.text(second));
      await t.pumpAndSettle();
      expect(find.textContaining('($second)'), findsOneWidget);
      await t.tap(find.text('取消').hitTestable());
      await t.pumpAndSettle();
      expect(device.actions.where((a) => a == 'watchSend'), hasLength(1));
      await close(t);
      expect(device.actions.last, 'watchCancel');
      expect(device.bands, everyElement(false));
    },
  );

  testWidgets(
    'closing an active Bluetooth scan cancels it and ignores late results',
    (t) async {
      final pending = Completer<List<Json>>();
      final device = _Watch()..scan = pending.future;
      await openSheet(t, device, size: const Size(850, 520));
      expect(find.text('正在搜索附近的安卓手表…'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(device.actions, ['watchDiscover', 'watchCancel']);
      pending.complete(targets);
      await t.pumpAndSettle();
      expect(find.text('Nexio Demo'), findsNothing);
      await close(t);
    },
  );

  testWidgets('dragging the title dismisses an active scan', (t) async {
    final pending = Completer<List<Json>>();
    final device = _Watch()..scan = pending.future;
    await openSheet(t, device);
    await t.drag(find.text('导出到安卓手表'), const Offset(0, 420));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
    expect(find.text('导出到安卓手表'), findsNothing);
    expect(device.actions, ['watchDiscover', 'watchCancel']);
    pending.complete([]);
    await close(t);
  });

  testWidgets(
    'a denied Bluetooth request is retryable even at large text in a short window',
    (t) async {
      final pending = Completer<List<Json>>();
      final device = _Watch()..scan = pending.future;
      await openSheet(t, device, size: const Size(320, 360), scale: 1.7);
      pending.completeError(
        PlatformException(code: 'WATCH', message: '需要蓝牙权限才能搜索手表'),
      );
      await t.pumpAndSettle();
      expect(find.text('需要蓝牙权限才能搜索手表'), findsOneWidget);
      device.scan = Future.value([]);
      await t.ensureVisible(find.text('重新搜索'));
      await t.pumpAndSettle();
      await t.tap(find.text('重新搜索'));
      await t.pumpAndSettle();
      expect(device.actions, ['watchDiscover', 'watchDiscover']);
      expect(find.textContaining('没有找到安卓手表'), findsOneWidget);
      expect(find.text('需要蓝牙权限才能搜索手表'), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'neither a drag nor back interrupts a write and partial replies do not count as sent',
    (t) async {
      final reply = Completer<Json>();
      final device = _Watch()..ack = reply.future;
      await openSheet(t, device);
      await t.pumpAndSettle();
      await t.tap(find.text('Nexio Demo'));
      await t.pumpAndSettle();
      await t.tap(find.text('发送').hitTestable().last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('正在发送到 Nexio Demo…'), findsOneWidget);
      await t.drag(find.text('导出到安卓手表'), const Offset(0, 420));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('正在发送到 Nexio Demo…'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump(const Duration(milliseconds: 600));
      expect(device.actions, ['watchDiscover', 'watchSend']);
      reply.complete({'bytes': 0, 'packets': 1});
      await t.pumpAndSettle();
      expect(find.text('已发送'), findsNothing);
      expect(find.text('未收到完整的写入确认'), findsOneWidget);
      expect(find.text('发送'), findsOneWidget);
      await close(t);
    },
  );
}
