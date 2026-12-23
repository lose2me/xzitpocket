import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/lesson_conflicts.dart';
import 'package:xzitpocket/domain/plans.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final date = monday.date;

  test(
    'same-name times merge by weekday, editing skips only its own record',
    () {
      final schedule = Schedule(
        start: date,
        courses: [
          Course(id: 'a', name: '数学', day: 1, weeks: [1, 3]),
          Course(id: 'b', name: '数学', day: 1, weeks: [2, 3]),
          Course(id: 'c', name: '数学', day: 3, weeks: [1, 5]),
        ],
      );
      final index = LessonConflicts(schedule);
      List<LessonConflict> check({String? editing}) => index.check(
        days: {3, 1},
        weeks: {3, 2, 1},
        first: 1,
        last: 1,
        editing: editing,
      );
      final both = check();
      expect(both.map((e) => e.day), [1, 3]);
      expect(both.first.weeks, [1, 2, 3]);
      expect(both.last.weeks, [1]);
      expect(check(editing: 'a').first.weeks, [2, 3]);
      expect(check(editing: 'c').single.name, '数学');
      expect(
        index.check(
          days: {1},
          weeks: {1},
          first: 1,
          last: 1,
          custom: const Span(525, 555),
        ),
        isEmpty,
      );
    },
  );

  test(
    'canceled lessons, make-ups and seasonal weekday times agree with the visible board',
    () {
      final routine = Routine().withPlans([
        {'effectiveMonth': 1, 'effectiveDay': 1},
        {
          'effectiveMonth': 12,
          'effectiveDay': 1,
          'weekdayTimes': {
            '5': {'morning_1': '07:40-08:25'},
          },
        },
      ]);
      final friday = date.addDays(4);
      final next = friday.addDays(7);
      final schedule = Schedule(
        start: date,
        routine: routine,
        holidays: [
          Holiday(friday, friday, '停课'),
          Holiday(friday.addDays(1), friday.addDays(1), '补课', follow: friday),
          Holiday(next, next, '放假'),
        ],
        courses: [
          Course(name: '物理', day: 5, weeks: [1, 2, 3]),
        ],
      );
      final conflicts = LessonConflicts(schedule);
      List<int> weeks(int time) => conflicts
          .check(
            days: {5},
            weeks: {1, 2, 3},
            first: 1,
            last: 1,
            custom: Span(time, time + 10),
          )
          .single
          .weeks;
      expect(weeks(465), [1]);
      expect(weeks(510), [3]);
      expect(weeks(480), [1, 3]);
    },
  );

  testWidgets('conflict details follow each range while the editor is open', (
    t,
  ) async {
    setup(t, const Size(390, 1080));
    final m = fixture();
    addTearDown(m.dispose);
    m.schedule.courses
      ..clear()
      ..add(Course(name: '考试复习', day: 1, weeks: [1, 2]))
      ..add(Course(name: '英语', day: 2, weeks: [1]));
    await show(t, m, Scaffold(body: EntryEditor(slot: Slot(date))));
    final hint = find.byKey(const ValueKey('lesson-conflicts'));
    expect(hint, findsNothing);
    Future<void> pick(String group, String item) async {
      await t.tap(
        find.descendant(
          of: find.byKey(ValueKey('course-$group')),
          matching: find.text(item),
        ),
      );
      await t.pumpAndSettle();
    }

    bool? state(String label) => t
        .widget<NexioCheckbox>(find.widgetWithText(NexioCheckbox, label))
        .value;
    await pick('weeks', '1');
    expect(state('单周'), isNull);
    expect(state('双周'), isFalse);
    expect(find.text('与「考试复习」在第 1 周重叠'), findsOneWidget);
    await pick('days', '二');
    await pick('weeks', '2');
    expect(state('单周'), isFalse);
    expect(state('双周'), isFalse);
    expect(t.widget<Text>(hint).data, '周一 与「考试复习」在第 1、2 周重叠\n周二 与「英语」在第 1 周重叠');
    await pick('weeks', '1');
    expect(find.text('周一 与「考试复习」在第 2 周重叠'), findsOneWidget);
    await pick('days', '一');
    expect(hint, findsNothing);
    expect(state('双周'), isNull);
    await t.tap(find.text('单周'));
    await t.pumpAndSettle();
    expect(state('单周'), isTrue);
    expect(state('双周'), isFalse);
    expect(hint, findsOneWidget);
    await t.tap(find.text('单周'));
    await t.pumpAndSettle();
    expect(state('单周'), isFalse);
    expect(hint, findsNothing);
    await close(t);
  });
}
