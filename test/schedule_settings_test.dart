import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Future<void> tap(WidgetTester t, String title) async {
    final text = find.text(title).first;
    await t.ensureVisible(text);
    await t.pumpAndSettle();
    await t.tap(text);
    await t.pumpAndSettle();
  }

  testWidgets(
    'a new semester keeps calendar and time rules but excludes lessons and week merges',
    (t) async {
      setup(t, const Size(412, 890));
      final model = fixture();
      addTearDown(model.dispose);
      final source = model.schedule
        ..name = '春季'
        ..start = monday.addDays(-28).date
        ..weeks = 18
        ..showInactive = false
        ..smartWeekend = true
        ..rules = [const WeekRule(3, 5, 2)]
        ..routine = Routine({
          'id': 8,
          'sectionTimes': {'morning_1': '08:10-08:46'},
          'weekdayTimes': {
            '2': {'morning_2': '09:05-09:32'},
          },
        })
        ..holidays = [Holiday(monday.date, monday.date, '校庆')]
        ..options = {
          'before': {'enabled': true, 'startSection': 3, 'endSection': 6},
        };
      await show(t, model, const ScheduleSettings());
      await tap(t, '开启新学期');
      await t.enterText(find.byType(TextFormField), '  春季 ');
      await tap(t, '创建');
      expect(find.text('该课表名称已存在'), findsOneWidget);
      expect(model.library.schedules, [source]);
      await t.enterText(find.byType(TextFormField), ' 秋季 ');
      await tap(t, '创建');
      expect(find.byType(NexioDatePicker), findsNothing);
      final dest = model.schedule;
      expect(dest.name, '秋季');
      expect(dest.start, monday.date);
      expect(dest.weekAt(monday), 1);
      expect(dest.weeks, 18);
      expect(dest.smartWeekend, isTrue);
      expect(dest.showInactive, isFalse);
      expect(dest.courseCount, 0);
      expect(dest.rules, isEmpty);
      expect(dest.routine.data.containsKey('id'), isFalse);
      expect(dest.routine.lessons(monday).first.span.start, 490);
      expect(dest.holidayOn(monday)?.name, '校庆');
      expect(dest.options, source.options);
      final reloaded = Library.fromJson(model.library.toJson());
      expect(reloaded.active.name, '秋季');
      expect(reloaded.agenda.single.seat, '15');
      expect(reloaded.active.holidayOn(monday)?.name, '校庆');
      dest.routine.setDay(2, {});
      dest.holidays.clear();
      dest.options['before']['enabled'] = false;
      expect(source.routine.customDays, {2});
      expect(source.holidays, hasLength(1));
      expect(source.options['before']['enabled'], true);
      expect(source.courseCount, 3);
      expect(source.rules, hasLength(1));
      await close(t);
    },
  );

  for (final width in [390.0, 1060.0]) {
    testWidgets(
      'comparison starts with current schedule, permits an empty grid and remembers choices at $width',
      (t) async {
        setup(t, Size(width, 852));
        final m = fixture();
        addTearDown(m.dispose);
        m.schedule.name = '白班';
        m.library.schedules.add(Schedule(name: '夜班'));
        await show(t, m, const SettingsPage());
        if (width < 840) await tap(t, '课表管理');
        expect(find.text('全部课表'), findsNothing);
        expect(find.text('课程管理'), findsNothing);
        await tap(t, '排班模式');
        await tap(t, '取消');
        expect(m.comparing, isFalse);
        await tap(t, '排班模式');
        await tap(t, '确定');
        expect(m.comparing, isTrue);
        expect(m.library.shifts, {'白班'});
        expect(find.byType(NexioSearch), findsNothing);
        expect(find.text('选择对比课表'), findsOneWidget);
        expect(find.text('课程提醒'), findsNothing);
        expect(find.text('显示非本周课程'), findsNothing);
        expect(find.text('白班'), findsOneWidget);
        expect(find.text('夜班'), findsOneWidget);
        await t.tap(find.byType(NexioCheckMark).first);
        await t.pumpAndSettle();
        expect(m.library.shifts, isEmpty);
        expect(m.comparing, isTrue);
        expect(m.comparison(1).count, 12);
        expect(m.comparison(1).days.expand((column) => column), isEmpty);
        await tap(t, '夜班');
        expect(m.library.shifts, {'夜班'});
        await tap(t, '退出排班模式');
        expect(m.comparing, isFalse);
        expect(find.byType(NexioSearch), findsOneWidget);
        expect(find.text('课程提醒'), findsOneWidget);
        if (width < 840) await tap(t, '课表管理');
        await tap(t, '排班模式');
        await tap(t, '确定');
        expect(m.library.shifts, {'夜班'});
        await close(t);
      },
    );
  }
}
