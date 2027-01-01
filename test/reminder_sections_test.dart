import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/reminder_sections.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/reminders.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final date = monday.date;
  Course lesson(int first, {int? last}) => Course(
    name: 'P$first',
    day: 1,
    weeks: [1],
    first: first,
    last: last ?? first,
  );
  Course custom(int time) =>
      Course(name: hm(time), day: 1, weeks: [1], custom: Span(time, time + 45));
  final sample = Schedule(
    start: date,
    courses: [
      lesson(1, last: 3),
      lesson(2),
      lesson(3),
      lesson(4),
      lesson(5),
      lesson(6),
      for (final t in [
        450,
        480,
        579,
        580,
        581,
        630,
        700,
        701,
        720,
        850,
        1380,
        1420,
      ])
        custom(t),
    ],
  );
  Json plan(
    Schedule s,
    int first,
    int last, {
    List<Agenda> agenda = const [],
    Json widget = const {},
  }) => ReminderPlan(
    schedule: s,
    now: date,
    settings: {
      'enabled': true,
      'next': true,
      'beforeFirst': first,
      'beforeLast': last,
      'before': 0,
      'finish': true,
    },
    agenda: agenda,
    widget: widget,
  ).build(daysAhead: 4);
  Set<String> alerts(Json data, String kind) => objects(
    data['alarms'],
  ).where((a) => a['kind'] == kind).map((a) => a.str('identity')).toSet();
  Set<String> names(Schedule s, int first, int last) {
    final sent = alerts(plan(s, first, last), 'next');
    return s.courses
        .where((c) => sent.contains(c.id))
        .map((c) => c.name)
        .toSet();
  }

  test(
    'CMP section filter uses inclusive start-time bounds, and zero keeps late classes',
    () {
      expect(names(sample, 1, 0), sample.courses.map((c) => c.name).toSet());
      expect(names(sample, 1, 4), {
        'P1',
        'P2',
        'P3',
        'P4',
        '08:00',
        '09:39',
        '09:40',
        '09:41',
        '10:30',
        '11:40',
      });
      expect(names(sample, 1, 2), {'P1', 'P2', '08:00', '09:39', '09:40'});
      expect(names(sample, 2, 2), {'P2', '09:39', '09:40'});
      expect(names(sample, 5, 0), {'P5', 'P6', '14:10', '23:00', '23:40'});
    },
  );

  test(
    'pre-class range does not suppress ongoing, end, agenda or widget rows',
    () {
      final s = Schedule(start: date, courses: [lesson(1), lesson(5)]);
      final event = Agenda(
        title: 'Meeting',
        date: date,
        span: const Span(460, 475),
        reminder: 5,
      );
      final data = plan(s, 4, 6, agenda: [event]);
      expect(alerts(data, 'next'), {s.courses.last.id});
      for (final kind in ['live', 'finish']) {
        expect(alerts(data, kind), s.courses.map((c) => c.id).toSet());
      }
      expect(alerts(data, 'agenda'), {event.id});
      expect(objects(data['events']), hasLength(2));
      final visible = plan(
        s,
        4,
        6,
        agenda: [event],
        widget: const {'agenda': true},
      );
      expect(objects(visible['events']), hasLength(3));
      expect(visible['alarms'], data['alarms']);
    },
  );

  test(
    'make-up days use the replaced weekday in the season active on the actual date',
    () {
      final s = Schedule(
        start: date,
        courses: [custom(480), custom(486), custom(524), lesson(1)],
        routine: Routine({
          'routines': [
            {'effectiveMonth': 1, 'effectiveDay': 1},
            {
              'effectiveMonth': 12,
              'effectiveDay': 22,
              'weekdayTimes': {
                '1': {'morning_1': '08:06-08:44'},
              },
            },
          ],
        }),
        holidays: [
          Holiday(date, date, 'Break'),
          Holiday(date.addDays(1), date.addDays(1), 'Swap', follow: date),
        ],
      );
      expect(names(s, 1, 1), {'P1', '08:06', '08:44'});
      final filter = ReminderSections({'beforeFirst': 2, 'beforeLast': 3}, 12);
      final records = s.on(date.addDays(1));
      expect(
        filter.includes(records.singleWhere((e) => e.course!.name == 'P1'), []),
        isFalse,
      );
      expect(
        filter.includes(
          records.singleWhere((e) => e.course!.name == '08:00'),
          [],
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'timing remembers the minute wheel, cancel and master off preserve drafts correctly',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const RemindersPage());
      Future<void> tap(String text) async {
        await t.tap(find.text(text));
        await t.pumpAndSettle();
      }

      NexioNumberPicker picker(int i) =>
          t.widget(find.byType(NexioNumberPicker).at(i));
      Future<void> set(int i, int value) async {
        picker(i).controller.jumpToValue(value);
        await t.pumpAndSettle();
      }

      await tap('开启提醒');
      final previous = m.reminderSettings;
      await tap('课中提醒');
      expect(find.text('提醒时机'), findsOneWidget);
      expect(picker(1).enabled, isFalse);
      expect(picker(1).controller.value, 10);
      await set(0, 1);
      expect(picker(1).enabled, isTrue);
      await set(1, 8);
      expect(find.text('距下课 8 分钟开始显示'), findsOneWidget);
      await tap('取消');
      expect(m.reminderSettings, previous);
      await tap('课中提醒');
      await set(0, 1);
      await set(1, 8);
      await tap('确定');
      expect(find.text('距下课 8 分钟'), findsOneWidget);
      await tap('课中提醒');
      await set(0, 0);
      expect(picker(1).enabled, isFalse);
      await tap('确定');
      expect(find.text('全程'), findsOneWidget);
      await tap('课中提醒');
      expect(picker(1).controller.value, 8);
      await set(0, 1);
      await set(1, 0);
      expect(find.text('仅在下课时提醒一次'), findsOneWidget);
      await tap('确定');
      expect(InClassTiming.read(m.reminderSettings).atEnd, isTrue);
      m.updateReminders({'live': true, 'dnd': true});
      await t.pumpAndSettle();
      await tap('开启提醒');
      for (final key in ['enabled', 'next', 'tomorrow', 'live', 'dnd']) {
        expect(m.reminderSettings[key], false, reason: key);
      }
      await tap('开启提醒');
      expect(m.reminderSettings['next'], true);
      expect(m.reminderSettings['tomorrow'], true);
      expect(m.reminderSettings['dnd'], false);
      await close(t);
    },
  );
  testWidgets(
    'a short landscape window scrolls to confirm while preserving an old 90 minute lead',
    (t) async {
      setup(t, const Size(640, 320));
      final m = fixture();
      addTearDown(m.dispose);
      m.prefs['reminders'] = {'enabled': true, 'period': 90};
      await show(t, m, const RemindersPage(), scale: 1.5);
      Future<void> tap(String text) async {
        final button = find.text(text);
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
      }

      await tap('课中提醒');
      expect(find.text('距下课 90 分钟开始显示'), findsOneWidget);
      await tap('确定');
      expect(m.reminderSettings['period'], 90);
      expect(t.takeException(), isNull);
      await close(t);
    },
  );

  testWidgets(
    'three dependent wheels commit together, cancellation restores the previous range',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const RemindersPage());
      Future<void> tap(String text) async {
        await t.ensureVisible(find.text(text));
        await t.pumpAndSettle();
        await t.tap(find.text(text));
        await t.pumpAndSettle();
      }

      NexioPickerController wheel(int i) => t
          .widget<NexioNumberPicker>(find.byType(NexioNumberPicker).at(i))
          .controller;
      Future<void> select(int i, int value) async {
        wheel(i).jumpToValue(value);
        await t.pumpAndSettle();
      }

      await tap('开启提醒');
      final original = object(m.prefs['reminders']);
      expect(original.flag('tomorrow'), isTrue);
      expect(original.flag('live'), isFalse);
      await tap('下节课提醒');
      expect(find.byType(NexioNumberPicker), findsNWidgets(3));
      await select(1, 3);
      expect(wheel(2).min, 3);
      await select(2, 5);
      await select(1, 6);
      expect(wheel(2).value, 6);
      await tap('取消');
      expect(m.prefs['reminders'], original);
      await tap('下节课提醒');
      expect(wheel(1).value, 1);
      await select(0, 8);
      await select(1, 2);
      await select(2, 7);
      await tap('确定');
      expect(m.prefs['reminders'], {
        ...original,
        'before': 8,
        'beforeFirst': 2,
        'beforeLast': 7,
      });
      await tap('下节课提醒');
      expect(wheel(2).value, 7);
      await select(2, 12);
      await tap('确定');
      expect(object(m.prefs['reminders']).integer('beforeLast'), 0);
      await close(t);
    },
  );
}
