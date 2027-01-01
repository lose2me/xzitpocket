import 'agenda.dart';
import 'course.dart';
import 'routine.dart';
import 'schedule_json.dart';
import 'special.dart';
import 'values.dart';

class Holiday {
  Holiday(
    this.start,
    this.end,
    this.name, {
    this.follow,
    this.custom = true,
    this.additional = const {},
  });
  final DateTime start, end;
  final String name;
  final DateTime? follow;
  final bool custom;
  final Json additional;
  bool get workday => follow != null || additional.integer('type') == 1;

  late final _first = start.dayKey, _last = end.dayKey;
  bool covers(DateTime date) => _covers(date.dayKey);
  bool _covers(int key) => key >= _first && key <= _last;

  factory Holiday.fromJson(Json j) {
    final start = parseDate(j['date']);
    final end = switch (j['endDate']) {
      null || '' => start,
      final value => parseDate(value),
    };
    final type = j['type'] ?? 0;
    final follow = parseDate(j['followDate']);
    if (start == null ||
        end == null ||
        start.isAfter(end) ||
        type != 0 && type != 1 ||
        type == 1 && start != end ||
        j['followDate'] != null && j['followDate'] != '' && follow == null) {
      throw const FormatException('节假日日期有误');
    }
    return Holiday(
      start,
      end,
      j.str('name'),
      follow: type == 1 ? follow : null,
      custom: j.flag('custom'),
      additional: {'type': j.integer('type')},
    );
  }
  Json toJson() => {
    'date': start.iso,
    'endDate': start == end ? '' : end.iso,
    'name': name,
    'type': workday ? 1 : 0,
    'followDate': follow?.iso ?? '',
    'custom': custom,
  };
}

class WeekRule {
  const WeekRule(this.first, this.second, this.cut);
  static const maxWeek = 200;
  final int first, second, cut;
  factory WeekRule.fromJson(Json j) {
    final r = WeekRule(
      j.integer('firstOriginalWeek'),
      j.integer('secondOriginalWeek'),
      j.integer('firstEndWeekday'),
    );
    if (r.first < 1 ||
        r.second > maxWeek ||
        r.second <= r.first ||
        r.cut < 1 ||
        r.cut >= 7 ||
        j.integer('firstStartWeekday', 1) != 1 ||
        j.integer('secondStartWeekday', r.cut + 1) != r.cut + 1 ||
        j.integer('secondEndWeekday', 7) != 7) {
      throw const FormatException('教学周重组区间错误');
    }
    return r;
  }
  Json toJson() => {
    'firstOriginalWeek': first,
    'secondOriginalWeek': second,
    'firstStartWeekday': 1,
    'firstEndWeekday': cut,
    'secondStartWeekday': cut + 1,
    'secondEndWeekday': 7,
  };
}

class Occurrence {
  const Occurrence({
    required this.date,
    required this.span,
    required this.week,
    required this.title,
    this.room = '',
    this.teacher = '',
    this.note = '',
    this.color = 0xff3482ff,
    this.course,
    this.agenda,
    this.inactive = false,
    this.cancelled = false,
    this.adjusted = false,
    this.source = '',
  });
  final DateTime date;
  final Span span;
  final int week, color;
  final String title, room, teacher, note, source;
  final Course? course;
  final Agenda? agenda;
  final bool inactive, cancelled, adjusted;
  DateTime get start => date.at(span.start);
  DateTime get end => date.at(span.end);
  String get id => course?.id ?? agenda?.id ?? '$title-$span';
  Json display({required bool showTeacher}) => {
    'teacher': showTeacher ? teacher : '',
    'color': color,
    'begin': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'date': date.iso,
    'start': hm(span.start),
    'finish': hm(span.end),
    'week': week,
  };
}

class Schedule {
  Schedule({
    this.name = '默认课表',
    DateTime? start,
    this.weeks = 20,
    this.smartWeekend = false,
    this.showInactive = true,
    this.folder = '默认文件夹',
    List<Course>? courses,
    List<CourseDraft>? drafts,
    Routine? routine,
    List<Holiday>? holidays,
    List<WeekRule>? rules,
    Json? options,
  }) : start = start ?? DateTime.now().date,
       courses = courses ?? [],
       drafts = drafts ?? [],
       routine = routine ?? Routine(),
       holidays = holidays ?? [],
       rules = rules ?? [],
       options = options ?? {};
  String name, folder;
  // Managed by LocalSnapshot only. Copies, shares and restores must never
  // inherit a device's sync subscriptions.
  String? localId;
  DateTime start;
  int weeks;
  bool smartWeekend, showInactive;
  List<Course> courses;
  List<CourseDraft> drafts;
  Iterable<CourseRecord> get allCourses =>
      courses.cast<CourseRecord>().followedBy(drafts);
  int get courseCount => courses.length + drafts.length;
  Routine routine;
  List<Holiday> holidays;
  List<WeekRule> rules;
  Json options;

  /// New terms share calendar rules, not classes or teaching-week overrides.
  Schedule nextSemester(String title, DateTime today) => Schedule(
    name: title,
    start: today.date,
    folder: '',
    weeks: weeks,
    smartWeekend: smartWeekend,
    showInactive: showInactive,
    routine: Routine({...routine.data, 'name': title}..remove('id')),
    holidays: [...holidays],
    options: ScheduleJson.options(options),
  );

  int weekAt(DateTime day) {
    final raw = (day.daysFrom(start.monday) / 7).floor() + 1;
    int compressed = 0;
    for (final r in rules) {
      if (raw < r.first) break;
      if (raw <= r.second) return r.first - compressed;
      compressed += r.second - r.first;
    }
    return raw - compressed;
  }

  bool isPause(DateTime day) {
    if (rules.isEmpty) return false;
    final raw = (day.daysFrom(start.monday) / 7).floor() + 1;
    return rules.any(
      (r) =>
          (raw > r.first || raw == r.first && day.weekday > r.cut) &&
          (raw < r.second || raw == r.second && day.weekday <= r.cut),
    );
  }

  DateTime dateOf(int week, int weekday) {
    int raw = week;
    for (final r in rules) {
      if (raw < r.first || raw == r.first && weekday <= r.cut) break;
      raw += r.second - r.first;
    }
    return start.monday.addDays((raw - 1) * 7 + weekday - 1);
  }

  /// Calendar dates are inclusive. A split week can span several Mondays.
  (DateTime, DateTime) get termDates =>
      (start.monday, dateOf(weeks, DateTime.sunday));

  void setCurrentWeek(int newWeek, DateTime today) {
    final shift = today.daysFrom(dateOf(newWeek, today.weekday));
    start = start.addDays(shift);
  }

  Holiday? holidayOn(DateTime day) {
    if (holidays.isEmpty || !options.flag('holidays', true)) return null;
    final key = day.dayKey;
    Holiday? found;
    for (final h in holidays) {
      if (h._covers(key) && (found == null || h.custom || !found.custom)) {
        found = h;
      }
    }
    return found;
  }

  /// A make-up class uses the weekday it replaces, in the season in force
  /// on its actual date.
  List<Lesson> lessonsOn(DateTime date) =>
      routine.lessons(date, holidayOn(date)?.follow?.weekday);

  bool _inSections(Course course, List<Lesson> lessons, Json rule) {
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

  List<Occurrence> on(
    DateTime date, {
    bool preview = false,
    bool includeSpecial = true,
    Iterable<Agenda> agenda = const [],
  }) {
    final results = <Occurrence>[];
    final holiday = holidayOn(date);
    final target = holiday?.follow ?? date;
    final week = weekAt(target);
    final rest = holiday != null && !holiday.workday;
    final next = holidays.isEmpty ? null : holidayOn(date.addDays(1));
    final nextRest = next != null && !next.workday;
    late final endRule = object(options['after']);
    late final beforeRule = object(options['before']);
    final resume = rest && !nextRest && endRule.flag('enabled');
    final paused = isPause(target) || rest && !resume;
    if (week >= 1 && week <= weeks && (!paused || preview)) {
      late final lessons = routine.lessons(date, target.weekday);
      for (final c in courses) {
        if (c.day != target.weekday) continue;
        final inactive = !c.weeks.contains(week);
        if (inactive && (!preview || !showInactive)) continue;
        final cancelled =
            paused ||
            resume && !_inSections(c, lessons, endRule) ||
            !rest && nextRest && _inSections(c, lessons, beforeRule);
        if (cancelled && !preview) continue;
        final range = c.range(lessons);
        if (range == null) continue;
        results.add(
          Occurrence(
            date: date,
            week: week,
            span: range,
            title: c.title,
            room: c.room,
            teacher: c.teacher,
            note: c.noteAt(week),
            color: c.color,
            course: c,
            inactive: inactive,
            cancelled: cancelled,
            adjusted: holiday?.workday == true,
            source: name,
          ),
        );
      }
      if (includeSpecial && !paused && !rest) {
        for (final item in objects(routine.forDate(date)['specialBlocks'])) {
          final span = item.blockTime;
          if (span == null) continue;
          final parts = objects(item['items']);
          final part = parts
              .where(
                (p) =>
                    target.weekday >= p.integer('startDay', 1) &&
                    target.weekday <= p.integer('endDay', 7),
              )
              .firstOrNull;
          if (part == null && parts.isNotEmpty) continue;
          final label = part?.str('name').trim() ?? '';
          results.add(
            Occurrence(
              date: date,
              span: span,
              week: week,
              title: label.isEmpty ? item.blockTitle : label,
              color: 0xff8b9bb3,
              source: name,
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
          week: weekAt(date),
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

  List<DateTime> visibleDates(int week, Iterable<Agenda> agenda) =>
      List.generate(
        dayCount(week, agenda: agenda),
        (i) => dateOf(week, i + 1),
        growable: false,
      );

  int dayCount(int week, {Iterable<Agenda> agenda = const []}) {
    if (!smartWeekend) return 7;
    for (int day = 7; day >= 6; day--) {
      if (on(dateOf(week, day), agenda: agenda).isNotEmpty) return day;
    }
    return 5;
  }

  int initialWeek(DateTime day, {Iterable<Agenda> agenda = const []}) {
    final week = weekAt(day).clamp(1, weeks);
    if (week < weeks &&
        week == weekAt(day) &&
        day.weekday > dayCount(week, agenda: agenda) &&
        !isPause(day)) {
      return week + 1;
    }
    return week;
  }

  // Replacement keys are stable across renaming and reordering; never combine
  // courses just because their name, teacher and time happen to match.
  void addAll(Iterable<CourseRecord> incoming, {bool replace = false}) {
    final next = replace ? <Course>[] : [...courses];
    final pending = replace ? <CourseDraft>[] : [...drafts];
    final ids = replace ? <String>{} : allCourses.map((e) => e.id).toSet();
    for (var c in incoming) {
      if (ids.contains(c.id)) c = c.copy(id: newId());
      ids.add(c.id);
      switch (c) {
        case Course():
          next.add(c);
        case CourseDraft():
          pending.add(c);
      }
    }
    courses = next;
    drafts = pending;
  }

  Json get settings => {
    'class_start_time': start.iso.replaceAll('-', '/'),
    'total_weeks': weeks,
    'smart_weekend': smartWeekend,
    'show_non_current_week': showInactive,
  };
  Json toJson() => {
    'schedule_name': name,
    'folder': folder,
    'semester_settings': settings,
    'courses': allCourses.map((e) => e.toJson()).toList(),
    'time_config': routine.toJson(),
    'teaching_week_reorganizations': {
      'schema_version': 1,
      'rules': rules.map((r) => r.toJson()).toList(),
    },
    'holidays': holidays.map((h) => h.toJson()).toList(),
    'options': ScheduleJson.options(options),
  };
  factory Schedule.fromJson(Json j) {
    for (final key in [
      'semester_settings',
      'settings',
      'time_config',
      'teaching_week_reorganizations',
    ]) {
      if (j[key] != null && j[key] is! Json) {
        throw const FormatException('课表设置无效');
      }
    }
    final prefs = object(j['semester_settings'] ?? j['settings']);
    final total = prefs.integer('total_weeks', 20);
    if (j.str('schedule_name', '默认课表').trim().isEmpty ||
        prefs.containsKey('total_weeks') && !isInteger(prefs['total_weeks']) ||
        total < 1 ||
        total > 100) {
      throw const FormatException('课表设置无效');
    }
    final rules = records(
      object(j['teaching_week_reorganizations'])['rules'],
    ).map(WeekRule.fromJson).toList()..sort((a, b) => a.first - b.first);
    for (int i = 1; i < rules.length; i++) {
      if (rules[i - 1].second >= rules[i].first) {
        throw const FormatException('教学周重组区间重叠');
      }
    }
    final schedule = Schedule(
      name: j.str('schedule_name', '默认课表'),
      start: parseDate(prefs['class_start_time']),
      folder: j.str('folder', '默认文件夹'),
      weeks: total,
      smartWeekend: prefs.flag('smart_weekend'),
      showInactive: prefs.flag('show_non_current_week', true),
      routine: Routine(object(j['time_config'])),
      holidays: records(j['holidays']).map(Holiday.fromJson).toList(),
      rules: rules,
      options: ScheduleJson.options(object(j['options'])),
    );
    if (j['courses'] is! List) throw const FormatException('课程列表损坏');
    if (prefs.containsKey('class_start_time') &&
        prefs['class_start_time'] != '' &&
        parseDate(prefs['class_start_time']) == null) {
      throw const FormatException('开课日期无效');
    }
    schedule.addAll(
      records(
        j['courses'],
      ).map((value) => CourseRecord.fromJson(value, total: total)),
    );
    return schedule;
  }
}
