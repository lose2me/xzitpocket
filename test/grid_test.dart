import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/domain/agenda.dart';

void main() {
  final d = DateTime(2026, 12, 21);
  Course course({
    int day = 1,
    int first = 1,
    Span? time,
    List<int> weeks = const [1],
  }) => Course(
    name: '数学',
    day: day,
    first: first,
    last: first,
    weeks: weeks,
    custom: time,
  );
  test('reflow keeps a fixed divider and variable early class aligned', () {
    const lessons = [
      Lesson(1, 0, 1, Span(480, 525), ''),
      Lesson(2, 1, 2, Span(770, 815), ''),
    ];
    final entries = Schedule(
      start: d,
      courses: [course(time: const Span(420, 450))],
    ).on(d);
    final a = GridAxis(lessons, entries, row: 90);
    final b = GridAxis(lessons, entries, row: 54);
    expect(b.reflowOffset(a, a.tops.first / 2), closeTo(b.tops.first / 2, .01));
    expect(b.reflowOffset(a, a.tops.last - 7), closeTo(b.tops.last - 7, .01));
    expect(b.reflowOffset(a, a.tops.last + 45), closeTo(b.tops.last + 27, .01));
    expect(a.reflowOffset(b, b.height + 15), closeTo(a.height + 15, .01));
  });

  test('timeline drag preserves lesson spans, exact starts and end of day', () {
    const lessons = [
      Lesson(1, 0, 1, Span(480, 525), ''),
      Lesson(2, 0, 2, Span(525, 570), ''),
      Lesson(3, 0, 3, Span(590, 635), ''),
      Lesson(4, 0, 4, Span(640, 685), ''),
    ];
    final s = Schedule(
      start: d,
      courses: [
        Course(name: '实验', day: 1, first: 1, last: 2, weeks: [1]),
        course(time: const Span(770, 825)),
      ],
    );
    final items = s.on(d);
    final axis = GridAxis(lessons, items, timeline: true, hour: 60);
    Slot? drop(double y, {int index = 0}) =>
        axis.dropCourse(d, items[index], top: y, leadingCenter: y + 22);
    expect(drop(-5), isNull);
    expect(drop(475)?.lesson?.index, 1);
    expect(drop(525)?.lesson?.index, 2);
    expect(drop(525)?.range?.end, 635);
    expect(drop(545)?.last, 3);
    expect(drop(575)?.lesson?.index, 3);
    expect(drop(1425)?.lesson?.index, 3);
    expect(drop(1425)?.last, 4);
    expect(drop(525)?.span, isNull);
    expect(drop(527, index: 1)?.lesson, isNull);
    expect(drop(527, index: 1)?.span?.start, 525);
    expect(drop(527, index: 1)?.span?.duration, 55);
    final grid = GridAxis(lessons, items);
    final last = grid.dropCourse(
      d,
      items.first,
      top: 3 * grid.row,
      leadingCenter: 3.5 * grid.row,
    );
    expect(
      last,
      isNull,
      reason: 'A section grid cannot fit two lessons on its last row',
    );
  });

  test(
    '#125 and PR 124: exact overlap and edited time do not leave stale items',
    () {
      final s = Schedule(
        start: d,
        courses: [
          course(),
          course(time: const Span(480, 525)),
        ],
      );
      for (final timeline in [false, true]) {
        s.courses[1] = course(time: const Span(480, 525));
        List<Block> blocks() => GridAxis(
          s.routine.lessons(),
          s.on(d),
          timeline: timeline,
        ).blocks(s.on(d));
        expect(blocks().single.items.length, 2);
        s.courses[1] = course(time: const Span(620, 645));
        expect(blocks().length, 2);
        expect(blocks().last.first.span.start, 620);
      }
    },
  );
  test(
    'PR 123: leading, intermission and late classes get positions on same scale',
    () {
      final s = Schedule(
        start: d,
        courses: [
          course(time: const Span(435, 480)),
          course(time: const Span(525, 535)),
          course(time: const Span(1340, 1400)),
          course(),
        ],
      );
      final a = GridAxis(s.routine.lessons(), s.on(d));
      expect(a.blocks(s.on(d)), hasLength(4));
      expect(a.position(435), closeTo(0, .01));
      expect(a.position(535) - a.position(525), greaterThanOrEqualTo(22));
      expect(a.position(1400), a.height);
      for (int i = 1; i <= 1440; i++) {
        expect(a.position(i), greaterThanOrEqualTo(a.position(i - 1)));
      }
    },
  );
  test(
    'partial overlap chains keep independent bounds, grouped counts and paint order',
    () {
      final s = Schedule(
        start: d,
        courses: [
          course(time: const Span(480, 540)),
          course(time: const Span(480, 510)),
          course(time: const Span(480, 510)),
          course(time: const Span(530, 560)),
          course(time: const Span(555, 575)),
          course(time: const Span(575, 600)),
          course(time: const Span(475, 500), weeks: [2]),
        ],
      )..showInactive = true;
      final entries = s.on(d, preview: true);
      for (final timeline in [false, true]) {
        final axis = GridAxis(s.lessonsOn(d), entries, timeline: timeline);
        final blocks = axis.blocks(entries);
        expect(blocks, hasLength(6));
        expect(blocks.map((b) => b.activeCount), [0, 2, 1, 1, 1, 1]);
        expect(blocks[1].bottom, axis.position(510));
        expect(blocks[2].bottom, axis.position(540));
        for (final block in blocks.take(5)) {
          expect(block.details.first, block.first);
          expect(block.details.toSet(), hasLength(6));
        }
        expect(blocks.last.details, hasLength(1));
        final layers = axis.layers(entries);
        expect(layers.first.first.inactive, isTrue);
        expect(layers.last.first.span.end, 510);
        final long = layers.firstWhere((b) => b.first.span.end == 540);
        expect(long.top, axis.position(480));
        expect(long.bottom, axis.position(540));
        expect(layers.last.bottom, axis.position(510));
        expect(long.details, contains(layers.last.first));
      }
    },
  );
  test('#49 #83: Saturday does not skip a Sunday course', () {
    final s = Schedule(start: d, smartWeekend: true, courses: [course(day: 7)]);
    expect(s.initialWeek(d.addDays(5)), 1);
    expect(s.dayCount(1), 7);
    expect(s.initialWeek(d.addDays(12)), 3);
  });
  test('holiday overrides and compressed weeks do not move an exam', () {
    final s = Schedule(
      start: d,
      courses: [course(day: 4)],
      rules: [const WeekRule(1, 3, 3)],
    );
    final date = d.addDays(17);
    final exam = Agenda(
      title: '考试',
      date: date,
      span: const Span(420, 460),
      seat: '7',
    );
    expect(s.dateOf(1, 4), date);
    expect(s.weekAt(date), 1);
    expect(s.on(d.addDays(3)), isEmpty);
    s.holidays.add(Holiday(date, date, '休'));
    expect(s.on(date, agenda: [exam]).single.agenda, exam);
    s.holidays.add(Holiday(d.addDays(5), d.addDays(5), '调', follow: date));
    expect(s.on(d.addDays(5), agenda: [exam]).single.title, '数学');
    for (int w = 1; w <= 20; w++) {
      for (int day = 1; day <= 7; day++) {
        final actual = s.dateOf(w, day);
        expect(s.weekAt(actual), w);
        expect(actual.weekday, day);
      }
    }
  });
  test('#26 #89 PR 118: independent zero-minute breaks, seasonal rollover', () {
    final r = Routine({
      'longBreakMorningEnabled': true,
      'longBreakMorning': 0,
      'longBreakAfternoonEnabled': false,
      'routines': [
        {'effectiveMonth': 6, 'morningStartHour': 7},
        {'effectiveMonth': 11, 'morningStartHour': 9},
      ],
    });
    final jan = r.lessons(DateTime(2027, 1, 1));
    expect(jan.first.span.start, 540);
    expect(jan[2].span.start, jan[1].span.end);
    expect(jan[6].span.start - jan[5].span.end, 10);
    expect(r.lessons(DateTime(2027, 6, 1)).first.span.start, 420);
  });
  test('overnight and per-week notes', () {
    final c = course(
      time: Span.parse('23:00-00:30', overnight: true),
    ).copy(note: '全', weekNotes: {1: '单'});
    expect(c.custom!.duration, 90);
    expect(Course.fromJson(c.toJson()).noteAt(1), '单');
    expect(c.noteAt(2), '全');
  });
}
