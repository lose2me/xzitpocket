import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/lesson_time.dart';
import 'support.dart';

typedef Result = ({Span time, String name});

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Result? saved;
  Future<void> start(WidgetTester t, Span time, {Lesson? base}) async {
    saved = null;
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    await show(
      t,
      m,
      Scaffold(
        body: Builder(
          builder: (c) => NexioButton(
            'open',
            onPressed: () async {
              saved = await sheet<Result>(
                c,
                LessonSheet(Lesson(1, 0, 1, time, ''), base: base),
              );
            },
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(NexioNumberPicker), findsNWidgets(4));
  }

  Future<void> save(WidgetTester t) async {
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
  }

  final wheels = find.byType(ListWheelScrollView);

  testWidgets(
    'manual editing preserves non-5-minute times and counts graphemes',
    (t) async {
      await start(t, const Span(492, 537));
      await t.enterText(find.byType(TextField), '早自习');
      await t.pump();
      expect(find.text('3/2'), findsOneWidget);
      expect(
        t.widget<NexioButton>(find.byType(NexioButton).last).onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField), 'e\u0301课');
      await t.pump();
      expect(find.text('2/2'), findsOneWidget);
      await save(t);
      expect(saved!.time.toString(), '08:12-08:57');
      expect(saved!.name, 'e\u0301课');
      await close(t);
    },
  );

  testWidgets(
    'restore default returns exact off-grid times after a week override',
    (t) async {
      await start(
        t,
        const Span(475, 525),
        base: const Lesson(1, 0, 1, Span(492, 537), ''),
      );
      await t.tap(find.text('恢复默认时间'));
      await t.pumpAndSettle();
      await save(t);
      expect(saved!.time.toString(), '08:12-08:57');
      await close(t);
    },
  );

  testWidgets(
    'confirmation reads the centre even while the minute wheel is coasting',
    (t) async {
      await start(t, const Span(480, 605));
      final wheel = t
          .widget<NexioNumberPicker>(find.byType(NexioNumberPicker).at(1))
          .controller;
      await t.fling(wheels.at(1), const Offset(0, -99), 1050);
      await t.pump(const Duration(milliseconds: 35));
      expect(wheel.position.isScrollingNotifier.value, isTrue);
      final minute = wheel.value * 5;
      expect(minute, isNot(0));
      await save(t);
      expect(saved!.time.start, 480 + minute);
      await close(t);
    },
  );

  testWidgets(
    'identical times reject confirmation and drag through midnight wraps',
    (t) async {
      await start(t, const Span(1380, 1385));
      await t.drag(wheels.at(3), const Offset(0, 69));
      await t.pumpAndSettle();
      await save(t);
      expect(saved, isNull);
      expect(find.text('开始和结束时间不能相同'), findsOneWidget);
      await t.drag(wheels.at(2), const Offset(0, -69));
      await t.pumpAndSettle();
      await save(t);
      expect(saved!.time.toString(), '23:00-00:00');
      expect(saved!.time.duration, 60);
      await close(t);
    },
  );

  test('manual editing one implicit time never shifts a following lesson', () {
    final r = Routine();
    final first = r.lessons().first;
    r.setLesson(first, const Span(475, 535), 'A');
    expect(r.lessons()[1].span.start, 535);
    r.validate();
    r.setLesson(first, const Span(1410, 1460), 'A');
    expect(() => r.validate(), throwsFormatException);
    expect(r.lessons()[1].span.start, 535);
    r.setLesson(first, const Span(480, 525), 'A');
    r.validate();
  });

  test('last overnight section occupies its whole row after round trip', () {
    final r = Routine();
    final last = r.lessons().last;
    r.setLesson(last, const Span(1410, 1460), '夜');
    r.validate();
    final restored = Routine(r.toJson())..validate();
    final day = monday.date;
    final s = Schedule(
      start: day,
      routine: restored,
      courses: [
        Course(
          name: '实验',
          day: 1,
          first: last.index,
          last: last.index,
          weeks: [1],
        ),
      ],
    );
    final events = s.on(day);
    final a = GridAxis(s.lessonsOn(day), events);
    final block = a.blocks(events).single;
    expect(events.single.span.toString(), '23:30-00:20');
    expect(events.single.span.duration, 50);
    expect(block.height, a.row);
    expect(block.bottom, a.height);
    expect(a.hit(day, a.height - 1)!.lesson!.label, '夜');
  });
}
