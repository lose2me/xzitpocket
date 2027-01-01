import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/teaching_span.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'support.dart';

void main() {
  final start = monday.date;
  Agenda event(int day, {Json repeat = const {}}) => Agenda(
    title: 'reading',
    date: start.addDays(day),
    span: const Span(600, 620),
    repeat: repeat,
  );
  final term = Schedule(
    start: start,
    weeks: 8,
    courses: [
      Course(name: 'art', day: 1, weeks: [2, 5]),
    ],
  );
  test(
    'only empty outer weeks are holidays; an empty library has no boundaries',
    () {
      final span = TeachingSpan(term, []);
      expect(
        [
          for (var i = 0; i < 10; i++)
            if (span.onBreak(i)) i,
        ],
        [1, 6, 7, 8, 9],
      );
      expect(TeachingSpan(Schedule(), []).onBreak(99), isFalse);
      final changed = TeachingSpan(term, [event(0), event(48), event(77)]);
      expect((changed.first, changed.last), (1, 7));
    },
  );
  test('recurrences span both edges inside the term only', () {
    final span = TeachingSpan(term, [
      event(-84, repeat: {'unit': 2, 'interval': 2}),
    ]);
    expect((span.first, span.last), (1, 7));
    final old = TeachingSpan(term, [
      event(-84, repeat: {'unit': 2, 'count': 6}),
    ]);
    expect((old.first, old.last), (2, 5));
  });
  test(
    'recurring events cover the first Monday and the last teaching week',
    () {
      final split = Schedule(
        start: start.addDays(2),
        weeks: 4,
        rules: [const WeekRule(1, 3, 3)],
      );
      final span = TeachingSpan(split, [
        event(0, repeat: {'unit': 2, 'interval': 5, 'count': 2}),
      ]);
      expect((span.first, span.last), (1, 4));
      expect(span.onBreak(4), isFalse);
      expect(span.onBreak(5), isTrue);
    },
  );
  test(
    'course queries and widgets share agenda-aware coverage on empty days',
    () {
      final data = ReminderPlan(
        schedule: term,
        now: start,
        settings: {},
        widget: {},
        agenda: [event(0)],
      ).build(courseQueries: true);
      final labels = object(object(data['widget'])['weekTitles']);
      final query = object(object(data['courseQuery'])['dates']);
      for (final (offset, text) in [
        (-1, '未开学'),
        (0, '第1周'),
        (17, '第3周'),
        (40, '放假中'),
      ]) {
        final key = start.addDays(offset).iso;
        expect(labels[key], text);
        expect(object(query[key])['week'], text);
      }
    },
  );
  testWidgets(
    'home and settings reflect semester boundaries and subsequent edits',
    (t) async {
      setup(t, const Size(390, 760));
      final m = fixture();
      addTearDown(m.dispose);
      m.library.agenda.clear();
      m.schedule.start = start.addDays(14);
      await show(t, m, const Home());
      expect(find.text('学期未开始'), findsOneWidget);
      m.schedule.start = start.addDays(-42);
      m.changed();
      await t.pumpAndSettle();
      expect(find.text('放假中'), findsOneWidget);
      await show(t, m, const SettingsPage());
      expect(find.textContaining('放假中'), findsOneWidget);
      m.setAgenda(event(0));
      await t.pumpAndSettle();
      expect(find.textContaining('第7周'), findsOneWidget);
      await close(t);
    },
  );
}
