import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/routines.dart';
import 'support.dart';

void main() {
  test('empty manual periods keep the original clock until Apply', () {
    final r = Routine({
      'quickTimeEnabled': false,
      'longBreakEnabled': false,
      'sectionTimes': <String, String>{},
    });
    expect(r.lessons().map((lesson) => lesson.span.toString()), [
      '08:00-08:45',
      '08:55-09:40',
      '10:00-10:45',
      '10:55-11:40',
      '14:00-14:45',
      '14:55-15:40',
      '16:00-16:45',
      '16:55-17:40',
      '18:30-19:15',
      '19:25-20:10',
      '20:30-21:15',
      '21:25-22:10',
    ]);
    r.applyQuickTimes();
    expect(r.lessons()[2].span.toString(), '09:50-10:35');
    expect(Routine(r.toJson()).lessons()[2].span.toString(), '09:50-10:35');
  });

  test('an empty seasonal clock inherits manual times by period', () {
    final r = Routine({
      'quickTimeEnabled': false,
      'classDuration': 35,
      'morningSections': 2,
      'longBreakEnabled': false,
      'sectionTimes': {'afternoon_1': '13:15-13:55'},
      'routines': [
        {'effectiveMonth': 1, 'sectionTimes': <String, String>{}},
      ],
    });
    for (final clock in [r, Routine(r.toJson())]) {
      final lessons = clock.lessons(monday);
      expect(lessons[1].span.toString(), '08:55-09:40');
      expect(lessons[2].span.toString(), '13:15-13:55');
      expect(lessons[8].span.toString(), '20:30-21:15');
    }
  });

  test(
    'explicit Apply replaces only the base times, preserves weekday overrides and accepts zero breaks',
    () {
      final r = Routine({
        'sectionNames': {'morning_2': '实验'},
        'sectionTimes': {'morning_1': '07:30-08:15'},
        'weekdayTimes': {
          '5': {'morning_1': '07:45-08:30'},
        },
      })..freezeTimes();
      final start = r.lessons().map((item) => item.span.toString()).toList();
      r.data.addAll({
        'classDuration': 40,
        'shortBreak': 0,
        'longBreakEnabled': true,
        'longBreakMorning': 0,
        'longBreakAfternoon': 8,
      });
      expect(r.lessons().map((item) => item.span.toString()), start);
      r.applyQuickTimes();
      final rows = r.lessons();
      expect(rows[0].span.toString(), '08:00-08:40');
      expect(rows[1].span.start, rows[0].span.end);
      expect(rows[1].name, '实验');
      expect(rows[2].span.start, rows[1].span.end);
      expect(rows[6].span.start, rows[5].span.end + 8);
      expect(r.lessons(monday, 5).first.span.start, 465);
      expect(r.data['quickTimeEnabled'], isFalse);
      final stored = Routine(r.toJson());
      expect(stored.lessons()[2].span.start, 560);
      expect(stored.lessons(monday, 5).first.span.start, 465);
    },
  );

  test(
    'a rejected recipe never overwrites the manual draft or its overrides',
    () {
      final r = Routine()..freezeTimes();
      r.data['classDuration'] = 140;
      final before = r.data['sectionTimes'];
      expect(r.applyQuickTimes, throwsFormatException);
      expect(r.data['sectionTimes'], same(before));
      expect(r.lessons().first.span.toString(), '08:00-08:45');
      r.data['classDuration'] = 45;
      r.setDay(2, {'morning_1': '07:50-08:53'});
      r.data['shortBreak'] = 0;
      expect(r.applyQuickTimes, throwsFormatException);
      expect(r.data['sectionTimes'], same(before));
      expect(r.customDays, {2});
    },
  );

  test(
    'legacy automatic mode uses parameters until materialized, with the break clamped to the displayed section',
    () {
      final r = Routine({
        'quickTimeEnabled': true,
        'morningSections': 2,
        'longBreakEnabled': true,
        'longBreakMorning': 20,
        'sectionTimes': {'morning_1': '07:00-07:20'},
      });
      expect(r.lessons().first.span.toString(), '08:00-08:45');
      expect(r.lessons()[1].span.toString(), '09:05-09:50');
      r.freezeTimes();
      expect(r.data['quickTimeEnabled'], isFalse);
      expect(r.lessons().first.span.toString(), '08:00-08:45');
    },
  );

  testWidgets(
    'opening the quick panel and accepting a nonstandard minute preserves times until Apply and Save',
    (t) async {
      setup(t, const Size(420, 1120));
      final m = fixture();
      addTearDown(m.dispose);
      m.schedule.routine = Routine({
        'sectionTimes': {'morning_1': '07:35-08:20'},
        'shortBreak': 8,
        'longBreakMorning': 8,
      });
      await show(t, m, const RoutinesPage());
      Future<void> tap(String label) async {
        final row = find.text(label).last;
        await t.ensureVisible(row);
        await t.pumpAndSettle();
        await t.tap(row);
        await t.pumpAndSettle();
      }

      await tap('默认作息');
      await tap('快捷设置时间');
      expect(find.text('8分钟'), findsOneWidget);
      await tap('课间休息');
      await tap('确定');
      await tap('大课间休息');
      await tap('上午大课间休息');
      await tap('确定');
      expect(find.text('第2节后 8分钟'), findsOneWidget);
      await tap('快捷设置时间');
      expect(find.text('07:35-08:20'), findsOneWidget);
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      expect(m.schedule.routine.lessons().first.span.start, 455);
      await tap('默认作息');
      expect(find.text('每节课时长'), findsNothing);
      await tap('快捷设置时间');
      await tap('应用');
      expect(m.schedule.routine.lessons().first.span.start, 455);
      await tap('快捷设置时间');
      expect(find.text('08:00-08:45'), findsOneWidget);
      await t.tap(find.byTooltip('保存'));
      await t.pumpAndSettle();
      expect(m.schedule.routine.lessons().first.span.start, 480);
      expect(m.schedule.routine.lessons()[1].span.start, 533);
      await close(t);
    },
  );
}
