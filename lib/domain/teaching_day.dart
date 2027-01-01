part of 'schedule.dart';

/// Resolves a date once per board column, reminder or export pass.
/// A make-up class follows [courseDate] but keeps the seasonal timetable
/// of [date]. Agenda events always follow the actual date.
class TeachingDay {
  TeachingDay._(this.schedule, this.date);

  final Schedule schedule;
  final DateTime date;
  late final holiday = schedule.holidayOn(date);
  late final courseDate = holiday?.follow ?? date;
  late final actualWeek = schedule.weekAt(date);
  late final courseWeek = courseDate == date
      ? actualWeek
      : schedule.weekAt(courseDate);
  late final isPause = schedule.isPause(courseDate);
  late final lessons = schedule.routine.lessons(date, courseDate.weekday);

  bool _inSections(Course course, Json rule) {
    if (!rule.flag('enabled')) return false;
    final a = rule.integer('startSection', 1);
    final b = rule.integer('endSection', 1);
    if (a < 1 || b < a || a > lessons.length) return false;
    final custom = course.custom;
    if (custom == null) return course.first <= b && course.last >= a;
    return lessons.any(
      (l) => l.index >= a && l.index <= b && l.span.intersects(custom),
    );
  }

  List<Occurrence> entries({
    bool preview = false,
    bool includeSpecial = true,
    Iterable<Agenda> agenda = const [],
  }) {
    final results = <Occurrence>[];
    final rest = holiday?.workday == false;
    late final nextRest = schedule.holidayOn(date.addDays(1))?.workday == false;
    late final endRule = object(schedule.options['after']);
    late final beforeRule = object(schedule.options['before']);
    final resume = rest && endRule.flag('enabled') && !nextRest;
    final paused = isPause || rest && !resume;
    if (courseWeek >= 1 &&
        courseWeek <= schedule.weeks &&
        (!paused || preview)) {
      for (final c in schedule.courses) {
        if (c.day != courseDate.weekday) continue;
        final inactive = !c.weeks.contains(courseWeek);
        if (inactive && (!preview || !schedule.showInactive)) continue;
        final cancelled =
            paused ||
            resume && !_inSections(c, endRule) ||
            !rest && _inSections(c, beforeRule) && nextRest;
        if (cancelled && !preview) continue;
        final range = c.range(lessons);
        if (range == null) continue;
        results.add(
          Occurrence(
            date: date,
            week: courseWeek,
            span: range,
            title: c.title,
            room: c.room,
            teacher: c.teacher,
            note: c.noteAt(courseWeek),
            color: c.color,
            course: c,
            inactive: inactive,
            cancelled: cancelled,
            adjusted: holiday?.workday == true,
            source: schedule.name,
          ),
        );
      }
      if (includeSpecial && !paused && !rest) {
        for (final item in objects(
          schedule.routine.forDate(date)['specialBlocks'],
        )) {
          final span = item.blockTime;
          if (span == null) continue;
          final parts = objects(item['items']);
          final part = parts
              .where(
                (p) =>
                    courseDate.weekday >= p.integer('startDay', 1) &&
                    courseDate.weekday <= p.integer('endDay', 7),
              )
              .firstOrNull;
          if (part == null && parts.isNotEmpty) continue;
          final label = part?.str('name').trim() ?? '';
          results.add(
            Occurrence(
              date: date,
              span: span,
              week: courseWeek,
              title: label.isEmpty ? item.blockTitle : label,
              color: 0xff8b9bb3,
              source: schedule.name,
            ),
          );
        }
      }
    }
    for (final a in agenda.where((e) => e.occursOn(date))) {
      results.add(
        Occurrence(
          date: date,
          span: a.span,
          week: actualWeek,
          title: a.title,
          room: a.room,
          note: a.note,
          agenda: a,
          color: a.color == 0 ? 0xff3482ff : a.color,
        ),
      );
    }
    return results..sort((a, b) => a.span.start.compareTo(b.span.start));
  }
}
