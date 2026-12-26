import 'agenda.dart';
import 'day.dart';
import 'day_calendar.dart';
import 'messages.dart';
import 'schedule.dart';
import 'values.dart';

part 'briefing_text.dart';

typedef _Line = ({String title, String note});

class Briefing {
  const Briefing(this.title, this.note, this.motifs, this.day, this.total);

  final String title, note;
  final List<DayMotif> motifs;
  final int day, total;

  static Briefing resolve(
    DayPlan plan,
    Iterable<Agenda> agenda,
    Messages messages,
  ) => _Writer(plan, messages).resolve(agenda);
}

class _Writer {
  _Writer(this.plan, this.messages);
  final DayPlan plan;
  final Messages messages;
  DateTime get date => plan.date;
  late final calendar = DayCalendar(date);
  late final seed = date.daysFrom(DateTime.utc(1970));
  late final today = plan.current;
  late final festival = calendar.festival;
  late final term = calendar.term;
  late final holiday = plan.holiday;
  late final rest = holiday != null && !holiday!.workday;
  late final workday = holiday?.workday == true;
  late final weekend = !workday && !rest && term == null && date.weekday >= 6;
  late final day = rest ? date.daysFrom(holiday!.start) + 1 : 0;
  late final total = rest ? holiday!.end.daysFrom(holiday!.start) + 1 : 0;
  late final observations = calendar.observances
      .map((e) => e.nameKey)
      .nonNulls
      .toList();
  late final courses = plan.lessons.events
      .where((e) => e.date == date)
      .toList();
  late final minutes = plan.now.hour * 60 + plan.now.minute;

  String tr(String key) => messages.tr(key);
  String fmt(String key, List<Object> args) => messages.fmt(key, args);
  String join(Iterable<String?> parts) =>
      parts.nonNulls.where((text) => text.isNotEmpty).join(tr('；'));
  String pick(List<String> lines, int salt, [List<Object> args = const []]) {
    final template = lines[(seed * 31 + salt * 17) % lines.length];
    return args.isEmpty ? tr(template) : fmt(template, args);
  }

  List<DayMotif> _motifs() {
    DayMotif? primary = festival;
    if (primary == null && rest) {
      primary = switch ((date.month, date.day)) {
        _ when term == DayMotif.qingming => DayMotif.qingming,
        (10, 1) => DayMotif.nationalDay,
        (5, 1) => DayMotif.laborDay,
        _ => DayMotif.holiday,
      };
    }
    if (!workday) primary ??= term;
    return {?primary, ...calendar.observances, ?term}.take(3).toList();
  }

  String _named(String key) => fmt('今天是%s', [tr(key)]);
  _Line _occasion(String key) =>
      (title: _named(key), note: tr(_dayNotes[key]!));

  _Line? _identity() {
    if (festival case final special?) return _occasion(special.nameKey!);
    if (rest) {
      final name = holiday!.name;
      final extra = term == DayMotif.qingming
          ? tr(_dayNotes['清明']!)
          : total > 1
          ? fmt('%s假期第 %d 天', [name, day])
          : tr('好好休息');
      return (
        title: fmt('今天是%s', [name]),
        note: join([extra, if (today && courses.isNotEmpty) tr('今天仍有课程安排')]),
      );
    }
    if (workday) return (title: tr('今天调休上课'), note: tr('别把闹钟关了'));
    if (term != null) return _occasion(term!.nameKey!);
    if (weekend) {
      return (
        title: pick(_weekendHeadlines, 4),
        note: today && courses.isNotEmpty
            ? tr('今天有课，别当成休息日')
            : pick(_weekendRestNotes, 5),
      );
    }
    return null;
  }

  String? _nextHoliday() {
    if (rest || festival != null) return null;
    final next = plan.nextHoliday;
    if (next == null) return null;
    final days = next.start.daysFrom(date);
    return switch (days) {
      1 => pick(_holidayCountdownTomorrow, 40, [next.name]),
      <= 7 => pick(_holidayCountdownDays, 40, [next.name, days]),
      _ => null,
    };
  }

  String _greeting() {
    final band = switch (plan.now.hour) {
      < 5 || >= 23 => 0,
      < 8 => 1,
      < 12 => 2,
      < 14 => 3,
      < 18 => 4,
      _ => 5,
    };
    return pick(_greetings[band], 100 + band);
  }

  String? _classes() {
    if (courses.isEmpty) {
      return weekend && festival == null ? null : pick(_noCoursesVariants, 20);
    }
    Occurrence? active, next;
    var ended = false;
    for (final item in courses) {
      final span = item.span;
      if (span.end <= minutes) {
        ended = true;
      } else if (span.start <= minutes) {
        if (active == null || span.end < active.span.end) active = item;
      } else {
        next ??= item;
      }
    }
    final current = active ?? next;
    if (current == null) return pick(_afterLastVariants, 21);
    final start = current.span.start;
    final period = tr(
      _periodNames[start < plan.afternoon
          ? 0
          : start < plan.evening
          ? 1
          : 2],
    );
    if (active != null) return pick(_periodInClassVariants, 25, [period]);
    return ended
        ? pick(_periodHasMoreVariants, 24, [period])
        : pick(_periodStartVariants, 23, [period]);
  }

  Briefing resolve(Iterable<Agenda> agenda) {
    final text = _text(agenda);
    return Briefing(text.title, text.note, _motifs(), day, total);
  }

  _Line _text(Iterable<Agenda> agenda) {
    final exams = _Exams.on(date, minutes, agenda, today);
    final occasion = observations.isEmpty
        ? null
        : _occasion(observations.first);
    final extra = observations.skip(1).map(_named);
    final weak = !rest && festival == null;
    if (!today) {
      final line = weak && occasion != null ? occasion : _identity();
      return (
        title: line?.title ?? pick(_plainDayHeadlines, 2),
        note: join([
          line?.note ?? pick(_plainDayNotes, 3),
          ...extra,
          if (exams.count > 0)
            exams.count == 1
                ? tr('当天有 1 场考试')
                : fmt('当天有 %d 场考试', [exams.count]),
        ]),
      );
    }

    String name(Agenda exam) =>
        exam.title.trim().isEmpty ? tr('考试') : exam.title;
    final next = exams.next;
    final active = exams.active;
    final urgent = active ?? next;
    if (urgent != null && urgent.span.start <= minutes + 30) {
      final ongoing = active != null;
      final time = ongoing ? urgent.span.end : urgent.span.start;
      return (
        title: ongoing
            ? pick(_ongoingExamHeadlines, 32)
            : pick(_imminentExamHeadlines, 30),
        note: join([
          pick(
            ongoing ? _ongoingExamNotes : _imminentExamNotes,
            ongoing ? 33 : 31,
            [name(urgent), hm(time)],
          ),
          occasion?.title,
          ...extra,
        ]),
      );
    }

    final later = next == null
        ? null
        : exams.remaining == 1
        ? fmt('今天 %s 有《%s》考试', [hm(next.span.start), name(next)])
        : fmt('今天还有 %d 场考试，下一场 %s《%s》', [
            exams.remaining,
            hm(next.span.start),
            name(next),
          ]);
    final finished = exams.count > 0 && next == null;
    final future = exams.count == 0 ? exams.future : null;
    final countdown = future == null
        ? null
        : future.date.daysFrom(date) == 1
        ? fmt('明天有《%s》考试', [name(future)])
        : fmt('距离《%s》考试还有 %d 天', [name(future), future.date.daysFrom(date)]);
    final vacation = _nextHoliday();
    final line = _identity();
    final notes = <String?>[];
    String headline;
    if (line != null) {
      if (weak && occasion != null) {
        headline = occasion.title;
        notes.addAll([occasion.note, if (!weekend) line.note, ...extra]);
      } else {
        headline = line.title;
        notes.add(line.note);
        if (!weak) {
          for (final key in observations) {
            if (!rest || festival != null || !holiday!.name.contains(key)) {
              notes.add(_named(key));
            }
          }
        }
      }
      notes.addAll([
        later,
        if (finished) pick(_examFinishedClauses, 36),
        countdown,
        vacation,
      ]);
    } else if (later != null || finished) {
      headline = later ?? pick(_examFinishedHeadlines, 34);
      notes.addAll([if (finished) pick(_examFinishedNotes, 35), vacation]);
    } else if (occasion != null) {
      headline = occasion.title;
      notes.addAll([occasion.note, ...extra, countdown, vacation]);
    } else {
      headline = countdown ?? vacation ?? _greeting();
      if (countdown != null) notes.add(vacation);
    }
    notes.add(_classes());
    return (title: headline, note: join(notes));
  }
}

/// Keep only the exams affecting this card. Scanning the agenda is linear,
/// including on days with overlapping exams or a large imported calendar.
class _Exams {
  int count = 0, remaining = 0;
  Agenda? active, next, future;

  _Exams.on(DateTime date, int now, Iterable<Agenda> agenda, bool today) {
    final limit = date.addDays(7);
    for (final exam in agenda) {
      if (!exam.exam) continue;
      if (exam.date == date) {
        count++;
        if (!today || exam.span.end <= now) continue;
        if (exam.span.start <= now) {
          if (active == null ||
              exam.span.end < active!.span.end ||
              (exam.span.end == active!.span.end && _earlier(exam, active!))) {
            active = exam;
          }
        } else {
          remaining++;
          if (next == null || _earlier(exam, next!)) next = exam;
        }
      } else if (today &&
          count == 0 &&
          exam.date.isAfter(date) &&
          !exam.date.isAfter(limit)) {
        if (future == null ||
            exam.date.isBefore(future!.date) ||
            (exam.date == future!.date &&
                _earlier(exam, future!, compareEnd: false))) {
          future = exam;
        }
      }
    }
  }

  static bool _earlier(Agenda a, Agenda b, {bool compareEnd = true}) {
    if (a.span.start != b.span.start) return a.span.start < b.span.start;
    if (compareEnd && a.span.end != b.span.end) return a.span.end < b.span.end;
    return a.title.compareTo(b.title) < 0;
  }
}
