import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/ui/drag_preview.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Future<AppModel> open(
    WidgetTester t, {
    bool repeating = false,
    bool timeline = false,
    bool neighbours = false,
    int last = 1,
    Span? custom,
  }) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    m.library.agenda.clear();
    if (timeline) m.style.addAll({'timeline': true, 'hourHeight': 60.0});
    m.schedule
      ..weeks = 3
      ..smartWeekend = true
      ..showInactive = false
      ..courses = [
        Course(
          id: 'moving',
          custom: custom,
          name: '移动实验',
          day: 2,
          first: 1,
          last: last,
          weeks: repeating ? [1, 3] : [1],
          weekNotes: const {1: '实验报告'},
        ),
        Course(
          id: 'weekend',
          name: '周末实践',
          day: 7,
          first: 4,
          last: 4,
          weeks: [2],
        ),
        if (neighbours) ...[
          Course(
            id: 'near',
            name: '相邻课',
            day: 4,
            first: 2,
            last: 2,
            weeks: [1],
          ),
          Course(id: 'far', name: '晚课', day: 1, first: 9, last: 9, weeks: [1]),
        ],
      ];
    await show(t, m, const Home());
    return m;
  }

  final card = find.byKey(const ValueKey('drag-moving-2026-12-22'));
  Future<({TestGesture finger, Offset origin})> hold(WidgetTester t) async {
    final center = t.getCenter(card);
    final finger = await t.startGesture(center);
    await t.pump(const Duration(milliseconds: 435));
    await t.pump();
    return (finger: finger, origin: center);
  }

  Future<void> wait(WidgetTester t, int ms) =>
      t.pump(Duration(milliseconds: ms));

  for (final reduced in [false, true]) {
    testWidgets(
      'landing wave follows distance and motion settings, reduced=$reduced',
      (t) async {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final m = await open(t, neighbours: true);
        final near = find.byKey(const ValueKey('drag-near-2026-12-24'));
        final far = find.byKey(const ValueKey('drag-far-2026-12-21'));
        double width(Finder item) =>
            t.getBottomRight(item).dx - t.getTopLeft(item).dx;
        final normal = width(near);
        final d = await hold(t);
        await d.finger.moveTo(Offset(199, d.origin.dy + 54));
        await t.pump();
        await d.finger.up();
        await t.pump();
        expect(m.schedule.courses.first.day, 3);
        expect(
          find.byType(LandingRipple),
          reduced ? findsNothing : findsNWidgets(2),
        );
        await wait(t, 100);
        expect(width(near), closeTo(normal, .01));
        await wait(t, 100);
        expect(width(near), closeTo(normal * (reduced ? 1 : 1.08), .01));
        expect(width(far), closeTo(normal, .01));
        await wait(t, 100);
        if (!reduced) expect(width(far), greaterThan(width(near)));
        await t.pumpAndSettle();
        expect(find.byType(LandingRipple), findsNothing);
        expect(find.byType(SettlingCourse), findsNothing);
        expect(width(near), closeTo(normal, .01));
        await close(t);
      },
    );
  }

  testWidgets(
    'leave before dwell cancels the turn and drops in the current week',
    (t) async {
      final m = await open(t);
      final d = await hold(t);
      await d.finger.moveTo(Offset(348, d.origin.dy));
      await wait(t, 460);
      await d.finger.moveTo(Offset(199, d.origin.dy + 54));
      await wait(t, 560);
      expect(find.text('第1周'), findsOneWidget);
      await d.finger.up();
      await t.pumpAndSettle();
      expect(m.schedule.courses.first.day, 3);
      expect(m.schedule.courses.first.first, 2);
      expect(m.schedule.courses.first.weeks, {1});
      await close(t);
    },
  );

  for (final dropEarly in [false, true]) {
    testWidgets(
      'drag from five to seven columns, release during slide=$dropEarly',
      (t) async {
        final m = await open(t);
        final d = await hold(t);
        await d.finger.moveTo(Offset(349, d.origin.dy));
        await wait(t, 499);
        expect(find.byKey(const ValueKey('drag-edge')), findsOneWidget);
        expect(find.text('第1周'), findsOneWidget);
        await wait(t, 2);
        await t.pump();
        expect(find.text('第2周'), findsOneWidget);
        expect(find.text('第1周 → 第2周', findRichText: true), findsOneWidget);
        await wait(t, dropEarly ? 80 : 400);
        await d.finger.moveTo(Offset(296, d.origin.dy + 54));
        await d.finger.up();
        await t.pumpAndSettle();
        await wait(t, 700);
        expect(find.text('第2周'), findsOneWidget);
        final moved = m.schedule.courses.first;
        expect(moved.weeks, {2});
        expect(moved.day, 6);
        expect(moved.first, 2);
        expect(moved.weekNotes, {2: '实验报告'});
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('回到本周'));
        await t.pumpAndSettle();
        expect(find.text('第1周'), findsOneWidget);
        expect(find.byTooltip('回到本周'), findsNothing);
        await close(t);
      },
    );
  }

  testWidgets('edge can continue across two weeks, stop at last and reverse', (
    t,
  ) async {
    final m = await open(t, repeating: true);
    final d = await hold(t);
    await d.finger.moveTo(Offset(350, d.origin.dy));
    for (final week in [2, 3, 3]) {
      await wait(t, 525);
      await t.pumpAndSettle();
      expect(find.text('第$week周'), findsOneWidget);
    }
    await d.finger.moveTo(Offset(12, d.origin.dy));
    await wait(t, 525);
    await t.pumpAndSettle();
    expect(find.text('第2周'), findsOneWidget);
    await d.finger.moveTo(Offset(100, d.origin.dy + 108));
    await d.finger.up();
    await t.pumpAndSettle();
    expect(
      m.schedule.on(monday.addDays(1).date).where((e) => e.id == 'moving'),
      isEmpty,
    );
    final courses = m.schedule.courses.where((c) => c.name == '移动实验').toList();
    expect(courses.map((c) => c.weeks.single), [3, 2]);
    expect(courses.last.weekNotes, {2: '实验报告'});
    expect(courses.first.weekNotes, isEmpty);
    await close(t);
  });

  for (final cancelled in [false, true]) {
    testWidgets('the moving card settles after pointer cancel=$cancelled', (
      t,
    ) async {
      final model = await open(t);
      final d = await hold(t);
      final pointer = Offset(220, d.origin.dy + 40);
      await d.finger.moveTo(pointer);
      await t.pump();
      await wait(t, 330);
      if (cancelled) {
        await d.finger.cancel();
      } else {
        await d.finger.up();
      }
      await t.pump();
      final key = cancelled
          ? card
          : find.byKey(const ValueKey('drag-moving-2026-12-23'));
      final first = t.getCenter(key);
      expect((first - pointer).distance, lessThan(2));
      await wait(t, 64);
      final middle = t.getCenter(key);
      await t.pumpAndSettle();
      final last = t.getCenter(key);
      expect((first - middle).distance, greaterThan(.5));
      expect((middle - last).distance, greaterThan(.5));
      expect(model.schedule.courses.first.day, cancelled ? 2 : 3);
      expect(find.byKey(const ValueKey('drag-landing')), findsNothing);
      expect(find.byKey(const ValueKey('drag-week-hint')), findsNothing);
      await close(t);
    });
  }

  testWidgets('timeline landing keeps original height across a long break', (
    t,
  ) async {
    final m = await open(t, timeline: true, last: 2);
    final initial = t.getSize(card);
    final d = await hold(t);
    // 08:00 to 10:50. Lessons 4 and 5 have a break between them.
    await d.finger.moveTo(Offset(207, d.origin.dy + 170));
    await t.pump();
    await wait(t, 370);
    final mask = find.byKey(const ValueKey('drag-landing'));
    expect(t.getSize(mask).height, closeTo(initial.height + 4, .1));
    expect(
      t.widget<Text>(find.byKey(const ValueKey('drag-start-time'))).data,
      '10:55',
    );
    await d.finger.up();
    await t.pumpAndSettle();
    expect(m.schedule.courses.first.first, 4);
    expect(m.schedule.courses.first.last, 5);
    expect(m.schedule.courses.first.custom, isNull);
    await close(t);
  });

  for (final custom in [false, true]) {
    testWidgets(
      'timeline drag keeps ${custom ? "minute range" : "lesson number"}',
      (t) async {
        final m = await open(
          t,
          timeline: true,
          custom: custom ? const Span(480, 527) : null,
        );
        final d = await hold(t);
        await d.finger.moveTo(Offset(201, d.origin.dy + 78));
        await t.pump();
        final clock = find.byKey(const ValueKey('drag-start-time'));
        final landing = find.byKey(const ValueKey('drag-landing'));
        expect(t.widget<Text>(clock).data, custom ? '09:20' : '08:55');
        expect(landing, findsOneWidget);
        await d.finger.up();
        await t.pumpAndSettle();
        expect(clock, findsNothing);
        expect(landing, findsNothing);
        final moved = m.schedule.courses.first;
        expect(moved.day, 3);
        if (custom) {
          expect(moved.custom?.start, 560);
          expect(moved.custom?.duration, 47);
        } else {
          expect(moved.first, 2);
          expect(moved.last, 2);
          expect(moved.custom, isNull);
        }
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'pointer cancellation never moves a course or opens the quick menu',
    (t) async {
      final m = await open(t);
      final d = await hold(t);
      await d.finger.moveTo(Offset(350, d.origin.dy));
      await wait(t, 250);
      await d.finger.cancel();
      await wait(t, 800);
      await t.pumpAndSettle();
      expect(find.text('第1周'), findsOneWidget);
      expect(m.schedule.courses.first.day, 2);
      expect(find.text('编辑'), findsNothing);
      await close(t);
    },
  );
}
