import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/day.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/today.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final date = monday.date;
  Occurrence item(int a, int b, {String? name}) => Occurrence(
    date: date,
    span: Span(a, b),
    week: 1,
    title: name ?? '$a',
    room: 'room %s',
    teacher: 'Jane',
  );
  final schedule = Schedule(start: date);
  DayPlan plan(int start, List<Occurrence> events) => DayPlan(
    date: date,
    now: date.at(start),
    schedule: schedule,
    today: events,
    yesterday: [],
  );
  test(
    'half-open overlap chains survive a period boundary and active events finish in alert order',
    () {
      final last = item(850, 950),
          long = item(711, 880),
          short = item(820, 853),
          after = item(950, 1140);
      final p = plan(851, [last, after, long, short]);
      expect(p.events, [long, short, last, after]);
      expect(p.active, [short, long, last]);
      expect(p.sections[1].single, [long, short, last]);
      expect(p.sections[2].single, [after]);
      expect(p.next, after);
    },
  );

  testWidgets(
    'overlapping classes are swipeable without changing date or leaking hidden fields',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture();
      addTearDown(model.dispose);
      model.style.addAll({'teacher': false, 'room': false});
      final first = model.schedule.courses.first;
      model.schedule.courses[0] = first.copy(custom: const Span(450, 560));
      await show(
        t,
        model,
        Scaffold(
          body: TodayBody(date: date, now: date.at(490)),
        ),
      );
      expect(find.text('正在上课 1/2').hitTestable(), findsOneWidget);
      expect(find.text('时间冲突 2 门'), findsOneWidget);
      expect(find.text('同节课'), findsNWidgets(2));
      expect(find.textContaining('Teacher Example'), findsNothing);
      expect(find.textContaining('教学楼 A 101'), findsNothing);
      expect(
        t
            .widget<NexioProgressBar>(find.byType(NexioProgressBar).first)
            .progress,
        closeTo(10 / 45, .001),
      );
      final dots = find.byType(NexioPageIndicator);
      final header = find.byKey(const ValueKey('assistant-pages'));
      final width = t.getSize(header).width;
      double page() => t.widget<NexioPageIndicator>(dots).position;
      expect(page(), 0);
      final from = t.getCenter(header) + Offset(width / 4, 0);
      final swipe = await t.startGesture(from);
      await swipe.moveBy(Offset(-width * .4, 0));
      await t.pump();
      expect(page(), closeTo(.4, .01));
      await swipe.up();
      await t.pumpAndSettle();
      expect(page(), 0);
      await t.dragFrom(from, Offset(-width * .6, 0));
      await t.pumpAndSettle();
      expect(page(), 1);
      expect(find.text('正在上课 2/2').hitTestable(), findsOneWidget);
      expect(find.text(first.name), findsNWidgets(2));
      await t.tap(find.text('正在上课 2/2'));
      await t.pumpAndSettle();
      expect(find.text('正在上课 1/2').hitTestable(), findsOneWidget);
      await t.tapAt(t.getCenter(dots) + const Offset(12, 0));
      await t.pumpAndSettle();
      expect(page(), 1);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text('正在上课 2/2').hitTestable(), findsOneWidget);
      await show(
        t,
        model,
        Scaffold(
          body: TodayBody(date: date, now: date.at(530)),
        ),
      );
      expect(dots, findsNothing);
      expect(find.text('正在上课').hitTestable(), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'last minute clock is current on the first frame back from the timetable',
    (t) async {
      setup(t, const Size(390, 844));
      var now = date.at(524).add(const Duration(seconds: 15));
      final model = AppModel(
        clock: () => now,
        persistent: false,
        preferences: {'tab': 0, 'weather': false, 'onboarded': true},
        data: Library(
          schedules: [
            Schedule(
              start: date,
              courses: [
                Course(name: 'Math', day: 1, first: 1, last: 1, weeks: [1]),
              ],
            ),
          ],
        ),
      );
      addTearDown(model.dispose);
      await show(t, model, const Home());
      expect(find.text('还剩 45 秒'), findsOneWidget);
      await t.tap(find.text('课程表'));
      await t.pumpAndSettle();
      now = now.add(const Duration(seconds: 20));
      await t.pump(const Duration(seconds: 20));
      await t.tap(find.text('今日'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      expect(find.text('还剩 25 秒'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'last minute clock uses elapsed time and progress tracks the actual lesson or break',
    (t) async {
      setup(t, const Size(390, 844));
      var now = date.at(524).add(const Duration(seconds: 15));
      final model = AppModel(
        clock: () => now,
        persistent: false,
        preferences: {
          'reminders': {'perSection': true},
        },
        data: Library(
          schedules: [
            Schedule(
              start: date,
              courses: [
                Course(name: 'Math', day: 1, first: 1, last: 2, weeks: [1]),
              ],
            ),
          ],
        ),
      );
      addTearDown(model.dispose);
      Future<void> render() => show(
        t,
        model,
        Scaffold(
          body: TodayBody(date: date, now: now),
        ),
      );
      await render();
      expect(find.text('还剩 45 秒'), findsOneWidget);
      now = now.add(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('还剩 44 秒'), findsOneWidget);
      now = date.at(527);
      await render();
      expect(find.text('课间休息'), findsOneWidget);
      expect(
        t
            .widget<NexioProgressBar>(find.byType(NexioProgressBar).first)
            .progress,
        closeTo(.2, .001),
      );
      await close(t);
    },
  );
}
