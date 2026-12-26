import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reschedule.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21), to = start.addDays(9);
  late Schedule s;
  setUp(() {
    s = Schedule(
      start: start,
      courses: [
        Course(
          name: '数学',
          day: 1,
          weeks: [1, 2],
          note: '长期',
          weekNotes: {1: '随堂测验', 2: '上交作业'},
        ),
        Course(name: '实习', day: 1, weeks: [1], first: 8, last: 8),
        Course(name: '天文', day: 1, weeks: [1], custom: const Span(1390, 1450)),
        Course(name: '物理', day: 3, weeks: [2]),
      ],
    );
  });
  group('copy into a section', () {
    late Occurrence src;
    setUp(() {
      s.courses[0] = s.courses.first.copy(
        last: 2,
        weeks: [1, 3, 5],
        weekNotes: {1: '随堂测验', 3: '交报告'},
      );
      src = s.on(start).first;
    });

    test('a copy in the current week transfers only the local note', () {
      final copy = s.planPaste(src, to, 3, allWeeks: false);
      expect(copy.id, isNot(src.id));
      expect(copy.day, 3);
      expect(copy.weeks, {2});
      expect(copy.note, '长期');
      expect(copy.weekNotes, {2: '随堂测验'});
      expect((copy.first, copy.last), (3, 4));
      expect(s.courses.first.weekNotes, {1: '随堂测验', 3: '交报告'});
      expect(s.courses, hasLength(4));
      expect(s.planPaste(src, to, 3, allWeeks: false).id, isNot(copy.id));
    });

    test('all weeks keeps the series even if the visible week is skipped', () {
      final copy = s.planPaste(src, to, 1, allWeeks: true);
      expect(copy.weeks, {1, 3, 5});
      expect(copy.weekNotes, src.course!.weekNotes);
      expect(copy.room, src.course!.room);
      expect(copy.teacher, src.course!.teacher);
      expect(copy.color, src.color);
      s.courses.add(copy);
      expect(s.on(to).single.title, '物理');
      expect(s.on(to.addDays(7)).single.note, '交报告');
    });

    test('a make-up day writes the teaching day and checks its classes', () {
      final saturday = start.addDays(5);
      s.holidays.add(Holiday(saturday, saturday, '调休', follow: to));
      final copy = s.planPaste(src, saturday, 2, allWeeks: false);
      expect(copy.weeks, {2});
      expect(copy.day, 3);
      s.courses.add(copy);
      expect(s.on(saturday).last.id, copy.id);
      expect(
        () => s.planPaste(src, saturday, 1, allWeeks: false),
        throwsFormatException,
      );
    });

    test(
      'hidden week, second section and custom time conflicts are atomic',
      () {
        final span = s.lessonsOn(to)[3].span;
        s.courses.add(Course(name: '实验', day: 3, weeks: [5], custom: span));
        final before = s.toJson();
        expect(
          () => s.planPaste(src, to, 3, allWeeks: true),
          throwsFormatException,
        );
        expect(s.planPaste(src, to, 3, allWeeks: false).weeks, {2});
        expect(s.toJson(), before);
      },
    );

    test('insufficient room, a closed day and a clock course cannot paste', () {
      expect(
        () => s.planPaste(src, to, s.routine.count, allWeeks: false),
        throwsFormatException,
      );
      expect(
        () => s.planPaste(s.on(start).last, to, 5, allWeeks: false),
        throwsFormatException,
      );
      s.holidays.add(Holiday(to, to, '放假'));
      expect(
        () => s.planPaste(src, to, 3, allWeeks: false),
        throwsFormatException,
      );
    });
  });

  group('single-meeting drag, matching CourseRepositoryCrossWeekMoveTest', () {
    test(
      'same slot in another week retains the ID and transfers this week’s note',
      () {
        final event = s.on(start).firstWhere((e) => e.title == '数学');
        final id = event.id;
        final count = s.courses.length;
        final result = s.moveMeeting(
          event,
          start.addDays(14),
          first: 1,
          last: 1,
        )!;
        expect(result.id, id);
        expect(result.weeks.toList(), [2, 3]);
        expect(result.weekNotes, {2: '上交作业', 3: '随堂测验'});
        expect(s.courses, hasLength(count));
        expect(s.on(start).map((e) => e.id), isNot(contains(id)));
        expect(s.on(start.addDays(14)).single.note, '随堂测验');
      },
    );
    test(
      'dragging to and from a make-up column edits the mapped teaching position',
      () {
        final saturday = start.addDays(5);
        s.holidays.add(Holiday(saturday, saturday, '调休', follow: to));
        final math = s.on(start).first;
        final moved = s.moveMeeting(math, saturday, first: 4)!;
        expect((moved.day, moved.weeks.single), (3, 2));
        expect(moved.weekNotes, {2: '随堂测验'});
        final item = s.on(saturday).singleWhere((e) => e.id == moved.id);
        expect(s.moveMeeting(item, to, first: 4), isNull);
        final back = s.moveMeeting(item, start, first: 1)!;
        expect(back.weekNotes, math.course!.weekNotes);
        expect(back.weeks, math.course!.weeks);
        expect(s.on(saturday).single.title, '物理');
      },
    );

    test('same series already meets at the destination, no overwrite', () {
      final event = s.on(start).firstWhere((e) => e.title == '数学');
      final before = [...s.courses];
      expect(s.moveMeeting(event, start.addDays(7)), isNull);
      expect(s.courses, before);
      expect(event.course!.weeks, {1, 2});
      expect(event.course!.weekNotes, {1: '随堂测验', 2: '上交作业'});
    });
    for (final custom in [false, true]) {
      final time = custom ? const Span(540, 590) : null;
      test(
        'a matching series with a gap absorbs only that week, custom=$custom',
        () {
          final origin = Course(
            id: 'a',
            name: '英语',
            day: 1,
            weeks: [1, 2],
            custom: custom ? const Span(600, 650) : null,
            weekNotes: {1: '自习', 2: '期末'},
          );
          final other = Course(
            id: 'b',
            name: '英语',
            day: 3,
            weeks: [1, 3],
            custom: time,
            weekNotes: {1: '课前测验'},
          );
          s.courses = [origin, other];
          final entry = s.on(start).single;
          final result = s.moveMeeting(entry, to, time: time)!;
          expect(s.courses.length, 2);
          expect(result.id, 'b');
          expect(result.weeks, {1, 2, 3});
          expect(result.weekNotes, {1: '课前测验', 2: '自习'});
          expect(s.courses.first.id, 'a');
          expect(s.courses.first.weekNotes, {2: '期末'});
          expect(s.on(to).single.note, '自习');
          expect(s.on(to).single.course?.custom, time);
        },
      );
      test('already occupied twins stay independent, custom=$custom', () {
        s.courses = [
          for (final day in [1, 3])
            Course(name: '英语', day: day, weeks: [1, 2], custom: time),
        ];
        final entry = s.on(start).single;
        final result = s.moveMeeting(entry, to, time: time)!;
        expect(result.weeks, {2});
        expect(s.on(to).length, 2);
        expect(s.on(to).map((e) => e.id).toSet().length, 2);
        expect(s.on(start), isEmpty);
        expect(s.on(start.addDays(7)).single.id, entry.id);
      });
    }
    test('other notes, colors and timing modes are never merged away', () {
      final original = Course(name: '课程', day: 1, weeks: [1]);
      final twin = original.copy(day: 3, weeks: [3]);
      s.courses = [
        original,
        twin.copy(note: '另一个班'),
        twin.copy(id: 'other', color: 0xff123456),
        twin.copy(id: 'clock', custom: const Span(480, 525)),
      ];
      final result = s.moveMeeting(s.on(start).single, to)!;
      expect(result.id, original.id);
      expect(result.weeks, {2});
      expect(s.courses.length, 4);
    });
    test(
      'an edit while hovering invalidates the old drag without lost changes',
      () {
        final entry = s.on(start).first;
        final i = s.courses.indexOf(entry.course!);
        s.courses[i] = s.courses[i].copy(name: '新名称');
        final before = [...s.courses];
        expect(() => s.moveMeeting(entry, to), throwsFormatException);
        expect(s.courses, before);
      },
    );
  });
  test(
    '#25 moving an entire day is reversible and only carries notes for that meeting',
    () {
      final original = [...s.courses];
      final exam = Agenda(
        title: '考试',
        date: to,
        span: const Span(480, 510),
        seat: '10',
      );
      s.routine.setDay(3, {'morning_1': '07:55-08:40'});
      final action = s.planDayMove(start, to, agenda: [exam]);
      expect(action.conflicts, {'考试', '物理'});
      expect(action.arrivals.map((e) => e.title), ['数学', '实习', '天文']);
      expect(action.arrivals.first.span.start, 475);
      expect(action.arrivals.last.end, to.addDays(1).at(10));
      expect(s.courses, original);
      expect(action.apply(), isTrue);
      expect(action.apply(), isFalse);
      expect(s.on(start), isEmpty);
      final tomorrow = s.on(to, agenda: [exam]);
      expect(tomorrow, hasLength(5));
      expect(tomorrow.first.note, '随堂测验');
      expect(s.on(start.addDays(7)).single.note, '上交作业');
      expect(s.courses.first.weekNotes.containsKey(1), isFalse);
      expect(s.courses.map((c) => c.id).toSet().length, s.courses.length);
      expect(action.undo(), isTrue);
      expect(s.courses, original);
    },
  );
  test(
    'if any class hits a disabled holiday interval no earlier edit leaks out',
    () {
      final orig = [...s.courses];
      s.holidays.add(Holiday(to.addDays(1), to.addDays(1), '假期'));
      s.options['before'] = {
        'enabled': true,
        'startSection': 8,
        'endSection': 8,
      };
      expect(() => s.planDayMove(start, to), throwsFormatException);
      expect(s.courses, orig);
      expect(s.on(start), hasLength(3));
      expect(() => s.planDayMove(to, start.addDays(-3)), throwsFormatException);
      expect(() => s.planDayMove(start, start), throwsFormatException);
      expect(() => s.planDayMove(start.addDays(1), to), throwsFormatException);
    },
  );
  test(
    'make-up dates do not silently rewrite a different teaching weekday',
    () {
      s.holidays.add(Holiday(to, to, '调休', follow: start));
      expect(() => s.planDayMove(start, to), throwsFormatException);
      expect(() => s.planDayMove(to, start.addDays(4)), throwsFormatException);
      expect(s.courses, hasLength(4));
    },
  );
  test('stale previews and undo operations preserve intervening edits', () {
    final old = s.planDayMove(start, to);
    s.courses[0] = s.courses[0].copy(note: '改变');
    expect(old.apply(), isFalse);
    final move = s.planDayMove(start, to);
    expect(move.apply(), isTrue);
    s.courses.removeLast();
    expect(move.undo(), isFalse);
    expect(s.on(to).where((e) => e.title == '物理'), isEmpty);
  });
}
