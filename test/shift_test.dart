import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/shift.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/shift_board.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  Course c(int a, int b, {int day = 1, int week = 1, String id = 'shared'}) =>
      Course(name: '数学$a', id: id, day: day, weeks: [week], first: a, last: b);

  test(
    'partially overlapping shifts split at actual starts and ends across lunch',
    () {
      final first = Schedule(
        name: '甲',
        start: monday,
        courses: [
          c(1, 4),
          c(5, 6, id: 'a'),
        ],
      );
      final second = Schedule(
        name: '乙',
        start: monday.addDays(-7),
        courses: [
          c(1, 2),
          c(4, 5, id: 'b'),
        ],
      );
      final col = ShiftWeek(first, [first, second], 1).days.first;
      expect(col.map((e) => (e.first, e.last)), [
        (1, 2),
        (3, 3),
        (4, 4),
        (5, 5),
        (6, 6),
      ]);
      expect(col.map((e) => e.events.length), [2, 1, 2, 2, 1]);
      expect(col[0].sources, {'甲', '乙'});
      expect(col[2].events.last.week, 1);
    },
  );

  test(
    'aligns the first afternoon slot despite unequal period sizes and keeps custom times',
    () {
      final first = Schedule(
        name: '甲',
        start: monday,
        courses: [c(5, 5)],
        smartWeekend: true,
      );
      final second = Schedule(
        name: '乙',
        start: monday,
        routine: Routine({'morningSections': 2}),
        courses: [
          c(3, 3),
          c(4, 4, day: 6, id: 'b'),
          Course(name: '训练', day: 1, weeks: [1], custom: const Span(400, 420)),
        ],
      );
      final data = ShiftWeek(first, [first, second], 1);
      expect(data.days, hasLength(6));
      expect(data.days.first.first.first, 5);
      expect(data.days.first.first.sources, {'甲', '乙'});
      expect(data.days.last.single.first, 6);
      expect(data.days.first.last.first, data.count + 1);
      expect(data.days.first.last.events.single.title, '训练');
    },
  );

  test(
    'a split teaching week is compared by actual calendar day, including paused days',
    () {
      final first = Schedule(
        name: '甲',
        start: monday,
        courses: [c(1, 2, day: 5)],
        rules: [const WeekRule(1, 3, 2)],
      );
      final other = Schedule(
        name: '乙',
        start: monday,
        courses: [c(1, 2, day: 5, week: 3)],
      );
      final data = ShiftWeek(first, [first, other], 1);
      expect(data.days[4].single.events.map((e) => e.week), [1, 3]);
      expect(data.dates[4], monday.date.addDays(18));
      final inverse = ShiftWeek(other, [first, other], 1);
      expect(inverse.days[4], isEmpty);
    },
  );

  for (final width in [320.0, 1280.0]) {
    testWidgets(
      'comparison stays read-only with one remaining source at $width',
      (t) async {
        setup(t, Size(width, 720));
        final model = fixture();
        final first = model.schedule
          ..name = '早班'
          ..courses = [c(1, 2)];
        final other = Schedule(name: '晚班', start: monday, courses: [c(1, 3)]);
        model.library.add(other);
        model.library.shifts = {first.name, other.name};
        model.put('tab', 0);
        model.put('shift', true);
        await show(t, model, const Home(), scale: 1.3);
        expect(find.byType(ShiftBoard), findsWidgets);
        expect(find.bySemanticsLabel('今日'), findsNothing);
        expect(find.bySemanticsLabel('排班课表'), findsOneWidget);
        expect(find.text('早班'), findsOneWidget);
        expect(find.text('晚班'), findsNWidgets(2));
        await t.tap(find.text('早班'));
        await t.pumpAndSettle();
        expect(find.text('课表详情'), findsOneWidget);
        expect(find.text('早班').hitTestable(), findsOneWidget);
        expect(find.text('数学1 第1-2节'), findsOneWidget);
        expect(find.text('编辑'), findsNothing);
        expect(find.byType(TextField), findsNothing);
        await t.tapAt(const Offset(8, 8));
        await t.pumpAndSettle();
        model.library.remove(first);
        model.changed();
        await t.pumpAndSettle();
        expect(model.comparing, isTrue);
        expect(model.library.shifts, {other.name});
        expect(find.text('晚班'), findsWidgets);
        model.setComparison(false);
        await t.pumpAndSettle();
        expect(model.comparing, isFalse);
        expect(model.library.shifts, {other.name});
        expect(find.bySemanticsLabel('今日'), findsOneWidget);
        expect(find.byType(ShiftBoard), findsNothing);
        expect(model.schedule.courses.single.last, 3);
        await close(t);
        model.dispose();
      },
    );
  }
}
