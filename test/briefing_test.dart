import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/translations.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/briefing.dart';
import 'package:xzitpocket/domain/chinese_calendar.dart';
import 'package:xzitpocket/domain/day.dart';
import 'package:xzitpocket/domain/day_calendar.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Translations.load();
  });
  final day = DateTime(2026, 12, 21);
  final winter = day.addDays(1);
  Agenda exam(String title, int start, int end, {DateTime? date}) =>
      Agenda(title: title, date: date ?? day, span: Span(start, end), seat: '');
  Briefing resolve(
    DateTime date, {
    int minute = 540,
    int language = 0,
    bool today = true,
    List<Holiday> holidays = const [],
    List<Agenda> agenda = const [],
    List<Span> classes = const [],
  }) {
    final plan = DayPlan(
      date: date,
      now: (today ? date : date.addDays(1)).at(minute),
      schedule: Schedule(start: date, holidays: holidays),
      today: [
        for (final span in classes)
          Occurrence(date: date, span: span, week: 1, title: '课程'),
      ],
      yesterday: const [],
    );
    return Briefing.resolve(plan, agenda, Translations.language(language));
  }

  test('lunar epoch, short eve, leap month and supported range', () {
    final lunar = ChineseCalendar.lunar;
    expect(lunar(DateTime(1900, 1, 30)), isNull);
    expect(lunar(DateTime(1900, 1, 31)), (
      year: 1900,
      month: 1,
      day: 1,
      leap: false,
    ));
    expect(lunar(DateTime(2025, 7, 25)), (
      year: 2025,
      month: 6,
      day: 1,
      leap: true,
    ));
    expect(lunar(DateTime(2026, 2, 16)), (
      year: 2025,
      month: 12,
      day: 29,
      leap: false,
    ));
    expect(lunar(winter), (year: 2026, month: 11, day: 14, leap: false));
    expect(lunar(DateTime(2101)), isNull);
    expect(resolve(DateTime(2026, 2, 16)).title, '今天是除夕');
    expect(resolve(DateTime(2026, 2, 17)).title, '今天是春节');
    expect(resolve(DateTime(2027, 2, 6)).motifs.first, DayMotif.springFestival);
    expect(resolve(DateTime(2101)).motifs.first, DayMotif.newYear);
  });

  test('all 201 years produce 24 terms with no gaps in lunar days', () {
    var day = DateTime.utc(1900);
    int? last;
    final terms = <int>[];
    while (day.year <= 2100) {
      final term = ChineseCalendar.solarTerm(day);
      if (term != null) terms.add(term);
      final l = ChineseCalendar.lunar(day);
      if (l != null) {
        if (l.day != 1 && l.day != (last ?? 0) + 1) fail('gap at $day');
        if (l.day == 1 && last != null && last != 29 && last != 30) {
          fail('short month at $day');
        }
        last = l.day;
      }
      day = day.add(const Duration(days: 1));
      if (day.month == 1 && day.day == 1) {
        expect(terms, List.generate(24, (i) => i));
        terms.clear();
      }
    }
  });

  test('observances follow weekdays and non-leap lunar dates', () {
    expect(resolve(DateTime(2026, 5, 10)).title, '今天是母亲节');
    expect(resolve(DateTime(2026, 6, 21)).motifs, [
      DayMotif.termXiazhi,
      DayMotif.fathersDay,
    ]);
    expect(resolve(DateTime(2026, 4, 4)).motifs, contains(DayMotif.hanshi));
    expect(resolve(DateTime(2026, 4, 5)).motifs, [DayMotif.qingming]);
    expect(resolve(winter).motifs, [DayMotif.termDongzhi]);
    expect(resolve(winter).title, '今天是冬至');
    expect(resolve(DateTime(2026, 12, 25)).title, '今天是圣诞节');
    expect(resolve(DateTime(2026, 11, 26)).title, '今天是感恩节');
  });

  test('holiday day counts, exam context and a seven-day horizon', () {
    final vacation = Holiday(day, day.addDays(4), '校庆');
    final second = resolve(
      winter,
      holidays: [vacation],
      classes: [const Span(480, 560)],
    );
    expect(second.title, '今天是校庆');
    expect((second.day, second.total), (2, 5));
    expect(second.motifs, [DayMotif.holiday, DayMotif.termDongzhi]);
    expect(second.note, contains('校庆假期第 2 天；今天仍有课程安排'));
    final countdown = resolve(day.addDays(-7), holidays: [vacation]);
    expect(countdown.title, contains('校庆'));
    expect(
      resolve(day.addDays(-8), holidays: [vacation]).title,
      isNot(contains('校庆')),
    );
    final swap = Holiday(day, day, '补班', follow: day.addDays(-1));
    expect(resolve(day, holidays: [swap]).title, '今天调休上课');
  });

  test(
    'exam boundaries use earliest end and have stable day-specific copy',
    () {
      final exams = [exam('物理', 480, 600), exam('数学', 500, 550)];
      Briefing at(int min) => resolve(day, minute: min, agenda: exams);
      expect(at(449).title, '今天还有 2 场考试，下一场 08:00《物理》');
      expect(at(450).title, '马上就要考试了');
      expect(at(479).note, contains('08:00 开考'));
      expect(at(480).note, contains('《物理》10:00 结束'));
      expect(at(500).note, contains('《数学》09:10 结束'));
      expect(at(550).note, contains('《物理》10:00 结束'));
      expect(at(600).title, contains('考试'));
      expect(at(600).note, isNot(contains('物理')));
      expect(
        resolve(day, minute: 500, agenda: exams.reversed.toList()).note,
        at(500).note,
      );
      final live = resolve(
        winter,
        minute: 325,
        agenda: [exam('高等数学', 295, 405, date: winter)],
      );
      expect(live.title, '正在答题中');
      expect(live.note, '《高等数学》06:45 结束，先易后难，别慌');
      expect(live.motifs, [DayMotif.termDongzhi]);
    },
  );

  test('only the current date describes the clock and upcoming exams', () {
    final events = [
      exam('远', 420, 500, date: day.addDays(8)),
      exam('后', 800, 900, date: day.addDays(7)),
      exam('先', 480, 560, date: day.addDays(7)),
    ];
    expect(resolve(day, agenda: events).title, '距离《先》考试还有 7 天');
    expect(resolve(day, agenda: [events.first]).title, isNot(contains('考试')));
    final tomorrow = exam('课程 %s', 600, 720, date: winter);
    expect(resolve(day, agenda: [tomorrow]).title, '明天有《课程 %s》考试');
    final preview = resolve(
      winter,
      today: false,
      agenda: [tomorrow],
      minute: 610,
    );
    expect(preview.note, contains('当天有 1 场考试'));
    expect(preview.note, isNot(contains('答题')));
    expect(
      preview.note,
      resolve(winter, today: false, agenda: [tomorrow], minute: 900).note,
    );
    final english = resolve(
      day,
      language: 4,
      agenda: [exam('CS 100%', 610, 720)],
    );
    expect(english.title, 'CS 100% exam today at 10:10');
  });

  test(
    'all date identities and variants translate without leaking format slots',
    () {
      final seen = <DayMotif>{};
      for (int i = 0; i < 366; i++) {
        final d = DateTime(2026, 1, 1 + i);
        for (int l = 0; l < 5; l++) {
          final result = resolve(d, language: l, minute: (i * 47) % 1440);
          final text = result.title + result.note;
          seen.addAll(result.motifs);
          if (result.title.isEmpty ||
              text.contains('%') ||
              text.contains(String.fromCharCode(183))) {
            fail('$d $l $text');
          }
          if (l == 4 && RegExp(r'[\u3400-\u9fff]').hasMatch(text)) {
            fail('$d $text');
          }
        }
      }
      expect(
        seen,
        containsAll(DayMotif.values.where((m) => m != DayMotif.holiday)),
      );
    },
  );
}
