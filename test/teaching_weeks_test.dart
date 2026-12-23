import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/holidays.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/teaching_weeks.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21);
  test(
    'prefer week four and skip existing spans, including the end of the term',
    () {
      final term = Schedule(start: start, weeks: 4);
      final first = WeekReorganization(term);
      expect(first.lastWeek, 5);
      expect(first.initial()!.first, 4);
      term.rules = [first.initial()!];
      expect(WeekReorganization(term).initial()!.first, 1);
      term.rules = [
        const WeekRule(1, 2, 3),
        const WeekRule(3, 4, 3),
        const WeekRule(5, 6, 3),
        const WeekRule(7, 8, 3),
      ];
      expect(WeekReorganization(term).initial(), isNull);
    },
  );

  test('shrinking the term permits repairs, not newly invalid rules', () {
    final term = Schedule(
      start: start,
      weeks: 5,
      rules: [const WeekRule(1, 4, 3), const WeekRule(8, 9, 4)],
    );
    final edit = WeekReorganization(term, term.rules.first);
    expect(edit.error(const WeekRule(1, 2, 5)), '重组规则超出本学期');
    term.weeks = 4;
    expect(edit.error(const WeekRule(1, 3, 3)), isNull);
    expect(edit.error(const WeekRule(3, 8, 4)), '与已有重组规则重叠');
    expect(edit.error(const WeekRule(5, 6, 4)), '重组规则超出本学期');
    expect(edit.error(const WeekRule(3, 3, 3)), '后半周应晚于前半周');
  });

  test(
    'preview, pause, week and weekday agree before and after a year boundary',
    () {
      final s = Schedule(start: start, rules: [const WeekRule(1, 3, 2)]);
      final change = WeekReorganization(s);
      const r = WeekRule(5, 6, 4);
      expect(change.weekOf(r), 3);
      s.rules = change.withRule(r);
      expect(s.teachingWeek(r), 3);
      for (int day = 1; day <= 7; day++) {
        expect(s.dateOf(3, day), s.originalDate(day <= 4 ? 5 : 6, day));
        expect(s.isPause(s.dateOf(3, day)), isFalse);
        expect(s.isPause(s.originalDate(day <= 4 ? 6 : 5, day)), isTrue);
      }
      expect(s.dateOf(4, 1), s.originalDate(7, 1));
    },
  );

  test(
    'suggest a date by name, newest first, with no duplicated or implicit assignments',
    () {
      final first = DateTime(2026, 10, 1);
      Holiday work(DateTime d, {DateTime? follow}) =>
          Holiday(d, d, '国庆节补班', follow: follow, additional: {'type': 1});
      final lateDay = work(first.addDays(9));
      final early = work(first.addDays(-11));
      final all = [
        early,
        lateDay,
        Holiday(first.addDays(-6), first.addDays(-4), '中秋节'),
        Holiday(first, first.addDays(6), '国庆节'),
      ];
      expect(HolidayCalendar.suggestedDay(early, all), first.addDays(5));
      expect(HolidayCalendar.suggestedDay(lateDay, all), first.addDays(6));
      expect(early.follow, isNull);
      all[1] = work(lateDay.start, follow: first.addDays(6));
      expect(HolidayCalendar.suggestedDay(early, all), first.addDays(5));
    },
  );
}
