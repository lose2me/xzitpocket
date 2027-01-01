import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/plans.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/routines.dart';
import 'support.dart';

Future<void> tap(WidgetTester t, String text) async {
  await t.tap(find.text(text).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'new plan previews the effective date and copies the active schedule only on Add',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      m.schedule.routine = Routine({
        'sectionTimes': {'morning_1': '07:36-08:26'},
        'specialBlocks': [
          {'startTime': '07:00', 'endTime': '07:36', 'name': '晨跑'},
        ],
      });
      await show(t, m, const RoutinesPage());
      await tap(t, '添加作息');
      expect(find.text('即「12月21日」起使用这套时间'), findsOneWidget);
      final controller = t
          .widget<NexioDatePicker>(find.byType(NexioDatePicker))
          .controller;
      controller.day.jumpToValue(31);
      await t.pumpAndSettle();
      controller.month.jumpToValue(2);
      await t.pumpAndSettle();
      expect(find.text('即「2月29日」起使用这套时间'), findsOneWidget);
      await t.enterText(find.byType(TextField), '春季作息');
      expect(m.schedule.routine.plans, hasLength(1));
      await tap(t, '添加');
      expect(find.text('春季作息'), findsOneWidget);
      expect(find.text('2月29日起生效'), findsOneWidget);
      final added = m.schedule.routine.plans.last;
      expect(added['name'], '春季作息');
      expect(objects(added['specialBlocks']).single['name'], '晨跑');
      expect(object(added['sectionTimes'])['morning_1'], '07:36-08:26');
      await tap(t, '添加作息');
      await tap(t, '取消');
      expect(m.schedule.routine.plans, hasLength(2));
      await close(t);
    },
  );

  testWidgets(
    'a seasonal plan uses the delete icon and still asks before removal',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      addTearDown(m.dispose);
      final base = m.schedule.routine.plans.single;
      m.schedule.routine = Routine({
        'routines': [
          base,
          {...base, 'id': 2, 'name': '夏季作息', 'effectiveMonth': 5},
        ],
      });
      await show(t, m, const RoutinesPage());
      await tap(t, '夏季作息');
      final label = find.text('删除作息');
      await t.scrollUntilVisible(
        label,
        360,
        scrollable: find
            .ancestor(
              of: find.byTooltip('保存'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      final button = find
          .ancestor(of: label, matching: find.byType(NexioPress))
          .first;
      final icon = find.descendant(
        of: button,
        matching: find.byType(NexioIcon),
      );
      expect(t.widget<NexioIcon>(icon).symbol, NexioSymbol.delete);
      await t.tap(label);
      await t.pumpAndSettle();
      expect(find.textContaining('确定要删除作息'), findsOneWidget);
      await tap(t, '取消');
      expect(m.schedule.routine.plans, hasLength(2));
      await close(t);
    },
  );

  testWidgets(
    'copy protects all numbered courses, selecting a sufficient schedule enables confirmation',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      addTearDown(m.dispose);
      m.schedule.courses.add(
        Course(name: '夜课', day: 1, weeks: [1], first: 10, last: 12),
      );
      m.library.schedules.addAll([
        Schedule(name: '短课表', routine: Routine({'eveningSections': 0})),
        Schedule(name: '整学期', routine: Routine({'morningStartMinute': 12})),
      ]);
      await show(t, m, const RoutinesPage());
      expect(find.text('完整复制该课表的节次与全部作息'), findsOneWidget);
      await tap(t, '从其他课表复制');
      expect(find.text('目标作息节次不足，会隐藏已有课程'), findsOneWidget);
      expect(
        t.widget<NexioButton>(find.byType(NexioButton).last).onPressed,
        isNull,
      );
      await tap(t, '选择课表');
      await tap(t, '整学期');
      expect(m.schedule.routine.lessons().first.span.start, 480);
      await tap(t, '确定复制');
      expect(m.schedule.routine.lessons().first.span.start, 492);
      expect(m.schedule.courses.last.last, 12);
      expect(m.schedule.routine, isNot(same(m.library.schedules.last.routine)));
      expect(find.text('已复制「整学期」的时间配置'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'a recipe with independent long breaks does not erase other periods',
    (t) async {
      setup(t, const Size(480, 1180));
      final m = fixture();
      addTearDown(m.dispose);
      m.schedule.routine = Routine({
        'longBreakMorningEnabled': true,
        'longBreakAfternoonEnabled': false,
        'longBreakEveningEnabled': false,
        'longBreakMorning': 30,
        'longBreakAfternoon': 20,
      });
      await show(t, m, const RoutinesPage());
      await tap(t, '默认作息');
      await tap(t, '快捷设置时间');
      await tap(t, '下午大课间休息');
      await tap(t, '应用');
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      final r = m.schedule.routine;
      expect(r.data['longBreakMorningEnabled'], isTrue);
      expect(r.data['longBreakAfternoonEnabled'], isTrue);
      expect(r.data['longBreakEveningEnabled'], isFalse);
      final lessons = r.lessons();
      expect(lessons[2].span.start - lessons[1].span.end, 30);
      expect(lessons[6].span.start - lessons[5].span.end, 20);
      expect(lessons[10].span.start - lessons[9].span.end, 10);
      await close(t);
    },
  );
}
