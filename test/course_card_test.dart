import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/course_label.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final day = monday.date;
  final lesson = Course(
    id: 'lab',
    name: '化学实验',
    day: 1,
    first: 1,
    last: 2,
    weeks: [1],
    color: 0xff00bcd4,
  );
  final original = Schedule(start: day, courses: [lesson]);
  final event = original.on(day).single;
  Widget card(Occurrence item, {bool active = false, Json style = const {}}) =>
      SizedBox(
        width: 42,
        height: 104,
        child: ScheduleCard(
          block: Block([item], 0, 104),
          style: style,
          wallpaper: false,
          active: active,
        ),
      );

  for (final dark in [false, true]) {
    testWidgets(
      'holiday and replacement badges stay with the affected lesson, dark=$dark',
      (t) async {
        setup(t, const Size(320, 680));
        final m = fixture(dark: dark);
        addTearDown(m.dispose);
        final replacement = day.addDays(3);
        final visit = Agenda(
          title: '读书会',
          date: replacement,
          span: const Span(610, 680),
        );
        final s = Schedule(
          start: day,
          courses: [lesson],
          holidays: [
            Holiday(day, day, '休息'),
            Holiday(replacement, replacement, '调休', follow: day),
          ],
        );
        final cancelled = s.on(day, preview: true).single;
        final [adjusted, normal] = s.on(replacement, agenda: [visit]);
        expect(normal.adjusted, isFalse);
        expect(adjusted.adjusted, isTrue);
        await show(
          t,
          m,
          Scaffold(
            body: Row(
              children: [
                card(cancelled, style: const {'solidText': true}),
                card(adjusted),
                card(normal),
                card(event),
              ],
            ),
          ),
          scale: 1.35,
        );
        final labels = t
            .widgetList<CourseLabel>(find.byType(CourseLabel))
            .toList();
        expect(
          labels[0].foreground,
          const Color(0xff9e9e9e).withValues(alpha: dark ? .28 : .45),
        );
        expect(labels[1].foreground, Color(lesson.color));
        expect(labels.last.foreground, Color(lesson.color));
        for (final (i, mark) in ['假', '调'].indexed) {
          final label = find.byType(CourseLabel).at(i);
          final badge = find.text(mark);
          expect(badge, findsOneWidget);
          final name = find.descendant(
            of: label,
            matching: find.text(lesson.name),
          );
          expect(t.getRect(label).contains(t.getCenter(badge)), isTrue);
          expect(
            t.getBottomRight(badge).dy,
            lessThanOrEqualTo(t.getTopLeft(name).dy),
          );
        }
        await close(t);
      },
    );
  }

  testWidgets(
    'the live outline fades outside the card, with no flash at first paint',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final active = ValueNotifier(true);
      addTearDown(active.dispose);
      await show(
        t,
        m,
        Scaffold(
          body: ValueListenableBuilder(
            valueListenable: active,
            builder: (_, value, child) => card(event, active: value),
          ),
        ),
      );
      final outline = find.byKey(const ValueKey('live-lab'));
      BorderSide stroke() {
        final deco =
            t.widget<DecoratedBox>(outline).decoration as ShapeDecoration;
        return (deco.shape as RoundedSuperellipseBorder).side;
      }

      expect(stroke().strokeOutset, 2);
      expect(stroke().color.a, 1);
      active.value = false;
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(stroke().color.a, inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 100));
      expect(outline, findsNothing);
      active.value = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(stroke().color.a, inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 60));
      expect(stroke().color.a, 1);
      await close(t);
    },
  );
}
