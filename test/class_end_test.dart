import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/day.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/today.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final date = monday.date, finish = monday.date.at(580);
  final course = Course(name: 'Last', day: 1, first: 1, last: 2, weeks: [1]);
  final early = Course(
    name: 'Early',
    day: 1,
    weeks: [1],
    custom: const Span(495, 533),
  );
  final later = Course(
    name: 'Later',
    day: 1,
    weeks: [1],
    custom: const Span(585, 655),
  );
  final schedule = Schedule(start: date);
  DayPlan phase(DateTime now, [List<Course>? courses]) => DayPlan(
    date: date,
    now: now,
    schedule: schedule,
    today: Schedule(start: date, courses: courses ?? [course, early]).on(date),
    yesterday: const [],
  );
  test(
    'only the last actual end, not a break, overlapping class, deletion or stale resume',
    () {
      final before = phase(date.at(579));
      expect(phase(finish).lastClassJustEnded(before), isTrue);
      expect(
        phase(
          finish.add(const Duration(milliseconds: 2500)),
        ).lastClassJustEnded(before),
        isTrue,
      );
      expect(
        phase(
          finish.add(const Duration(milliseconds: 2501)),
        ).lastClassJustEnded(before),
        isFalse,
      );
      expect(phase(finish).lastClassJustEnded(phase(finish)), isFalse);
      expect(
        phase(date.at(525)).lastClassJustEnded(phase(date.at(524))),
        isFalse,
      );
      expect(
        phase(date.at(533)).lastClassJustEnded(phase(date.at(532))),
        isFalse,
      );
      expect(
        phase(finish, [course, later]).lastClassJustEnded(before),
        isFalse,
      );
      expect(phase(finish, []).lastClassJustEnded(before), isFalse);
      expect(phase(finish.addDays(1)).lastClassJustEnded(before), isFalse);
    },
  );

  for (final mode in [
    'normal',
    'haptics off',
    'reduced motion',
    'hidden',
    'preview',
    'paused',
  ]) {
    testWidgets('end of class, $mode', (t) async {
      setup(t, const Size(390, 844));
      var current = date.at(579);
      final m = AppModel(persistent: false, clock: () => current);
      m.schedule.start = date;
      addTearDown(m.dispose);
      m.prefs['haptic'] = mode != 'haptics off';
      m.schedule.courses = [course, early];
      m.library.agenda.clear();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pulses = <String>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          pulses.add(call.arguments.toString());
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      Future<void> render(DateTime now) => show(
        t,
        m,
        MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            disableAnimations: mode == 'reduced motion',
          ),
          child: TickerMode(
            enabled: mode != 'hidden',
            child: Scaffold(
              body: TodayBody(
                date: date,
                now: now,
                preview: mode == 'preview' ? const {} : null,
              ),
            ),
          ),
        ),
      );
      final effect = find.byKey(const ValueKey('class-end-fireworks'));
      await render(date.at(579));
      expect(effect, findsNothing);
      if (mode == 'paused') {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        addTearDown(
          () => t.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
      }
      current = finish;
      await render(finish);
      final visible = mode == 'normal' || mode == 'haptics off';
      expect(effect, visible ? findsOneWidget : findsNothing);
      if (mode == 'paused') {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }
      for (int i = 0; i < 88; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(effect, findsNothing);
      if (mode == 'normal') {
        expect(pulses.length, inInclusiveRange(3, 17));
      } else {
        expect(pulses, isEmpty);
      }
      await render(finish);
      expect(effect, findsNothing);
      await close(t);
    });
  }
}
