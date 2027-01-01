import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/course_access.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

class _Receiver extends Device {
  bool enabled = false;
  final List<bool> writes = [];

  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    expect(method, 'courseAccess');
    if (args is bool) {
      writes.add(args);
      enabled = args;
    }
    return {'enabled': enabled, 'package': 'local.calendar'} as T;
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final date = monday.date;
  final course = Course(
    name: '实验课',
    day: 1,
    weeks: [1, 3],
    first: 2,
    last: 3,
    teacher: '隐藏教师',
    note: '内部备注',
  );
  final testDay = date.addDays(1);
  final workday = Holiday(testDay, testDay, '调休', follow: date);
  final plan = ReminderPlan(
    schedule: Schedule(start: date, courses: [course], holidays: [workday]),
    settings: {'enabled': true, 'tomorrow': true, 'summary': 810},
    widget: {'teacher': false, 'agenda': true},
    now: date,
    agenda: [
      Agenda(
        title: '个人安排',
        date: date,
        span: const Span(1080, 1230),
        seat: 'A105',
      ),
    ],
  );

  test('Android course metadata omits agenda, teacher and notes', () {
    expect(plan.build(daysAhead: 3).containsKey('courseQuery'), isFalse);
    final data = plan.build(daysAhead: 3, courseQueries: true);
    final raw = object(data['courseQuery']);
    final dates = object(raw['dates']);
    expect(object(dates[testDay.iso])['week'], '第1周');
    expect(
      object(dates[date.iso])['tomorrowAt'],
      date.at(810).millisecondsSinceEpoch,
    );
    expect(
      numbers(object(data['widget'])['tomorrowAt']).first,
      date.at(1230).millisecondsSinceEpoch,
    );
    final classes = objects(
      data['events'],
    ).where((e) => e.flag('course')).toList();
    expect(classes, hasLength(2));
    expect(classes.last['date'], testDay.iso);
    expect(classes.last['id'], course.id);
    expect(classes.last['section'], '第2-3节');
    final allowed = jsonEncode([raw, classes]);
    for (final private in ['个人安排', '内部备注', '隐藏教师', 'A105']) {
      expect(allowed, isNot(contains(private)));
    }
    expect(
      objects(data['events']).singleWhere((e) => e.flag('agenda'))['id'],
      isNull,
    );
  });

  test(
    'week boundary and gaps distinguish holidays and empty middle weeks',
    () {
      final data = plan.build(daysAhead: 28, courseQueries: true);
      final dates = object(object(data['courseQuery'])['dates']);
      expect(object(dates[date.addDays(-1).iso])['week'], '未开学');
      expect(object(dates[date.addDays(7).iso])['week'], '第2周');
      expect(object(dates[date.addDays(21).iso])['week'], '放假中');
    },
  );

  testWidgets(
    'only explicit confirmation enables access, disabling is immediate',
    (t) async {
      setup(t, const Size(328, 520));
      final device = _Receiver();
      final app = AppModel(device: device, persistent: false);
      addTearDown(app.dispose);
      await show(t, app, const Scaffold(body: CourseAccess()));
      await t.pumpAndSettle();
      final title = find.text('供其他应用读取课程');
      await t.tap(title);
      await t.pumpAndSettle();
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(device.writes, isEmpty);
      await t.tap(title);
      await t.pumpAndSettle();
      await t.tap(find.text('允许'));
      await t.pumpAndSettle();
      expect(device.writes, [true]);
      expect(find.text('content://local.calendar.courses'), findsOneWidget);
      await t.tap(title);
      await t.pumpAndSettle();
      expect(device.writes, [true, false]);
      expect(find.text('复制查询地址和权限名'), findsNothing);
      expect(app.prefs, isEmpty);
      await close(t);
    },
  );
}
