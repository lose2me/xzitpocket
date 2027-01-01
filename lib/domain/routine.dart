import 'schedule_json.dart';
import 'values.dart';

class Lesson {
  const Lesson(this.index, this.period, this.relative, this.span, this.name);
  final int index, period, relative;
  final Span span;
  final String name;
  String get key => '${periodKeys[period]}_$relative';
  String get label => name.isEmpty ? '$index' : name;
}

class SectionOverlap extends FormatException {
  SectionOverlap(this.first, this.second, this.weekday)
    : super(
        '${weekday == null ? '' : '周${days[weekday - 1]}'}第${second.index}节与上一节时间冲突',
      );

  final Lesson first, second;
  final int? weekday;
}

/// The base times and all seasonal variants share one section numbering.
/// Weekday overrides are sparse and never change the following section.
class Routine {
  Routine([Json? source])
    : data = source == null
          ? <String, dynamic>{}
          : ScheduleJson.routine(source);
  final Json data;
  List<int> get counts => [
    for (final key in periodKeys) data.integer('${key}Sections', 4).clamp(0, 6),
  ];
  int get count => counts.fold(0, (a, b) => a + b);
  List<Json> get seasons => objects(data['routines']);
  Json forDate(DateTime date) {
    final list = seasons;
    if (list.isEmpty) return data;
    int order(Json item) =>
        item.integer('effectiveMonth', 1) * 100 +
        item.integer('effectiveDay', 1);
    list.sort((a, b) => order(a).compareTo(order(b)));
    final current = list.lastWhere(
      (e) => order(e) <= date.month * 100 + date.day,
      orElse: () => list.last,
    );
    return _effective(current);
  }

  // An empty season inherits the base slots. Weekday overrides are local
  // to the season, so they never leak from the previous timetable.
  Json _effective(Json plan) => {
    ...data,
    ...plan,
    if (plan['sectionTimes'] case Map times when times.isEmpty)
      'sectionTimes': data['sectionTimes'],
    'weekdayTimes': plan['weekdayTimes'] ?? const <String, dynamic>{},
  };

  List<Lesson> lessons([DateTime? date, int? weekday]) =>
      _lessons(forDate(date ?? DateTime.now()), weekday ?? date?.weekday);

  static Span? _time(String value) {
    if (value.isEmpty) return null;
    final span = Span.parse(value, overnight: true);
    if (span == null || span.duration == 1440) {
      throw const FormatException('请检查上下课时间');
    }
    return span;
  }

  List<Lesson> _lessons(Json source, int? weekday) {
    final quick = source.flag('quickTimeEnabled');
    final names = object(source['sectionNames']),
        slots = quick
            ? const <String, dynamic>{}
            : object(source['sectionTimes']);
    final overrides = weekday == null
        ? const <String, dynamic>{}
        : object(object(source['weekdayTimes'])['$weekday']);
    final all = <Lesson>[];
    final amount = counts;
    for (int i = 0; i < 3; i++) {
      if (amount[i] == 0) continue;
      final p = periodKeys[i], cap = p[0].toUpperCase() + p.substring(1);
      // CMP keeps the quick editor's draft in manual mode. A period
      // without saved slots uses the built-in times until Apply is pressed.
      final defaults =
          source['quickTimeEnabled'] == false &&
          !slots.keys.any((key) => key.startsWith('${p}_'));
      final clock = defaults ? const <String, dynamic>{} : source;
      final duration = clock.integer('classDuration', 45).clamp(1, 240);
      final large = clock.flag(
        'longBreak${cap}Enabled',
        clock.flag('longBreakEnabled', !quick),
      );
      var next =
          clock.integer('${p}StartHour', const [8, 14, 18][i]) * 60 +
          clock.integer('${p}StartMinute', i == 2 ? 30 : 0);
      final after = clock.integer('longBreak${cap}Section', 2);
      final longAfter = quick && amount[i] > 1
          ? after.clamp(1, amount[i] - 1)
          : after;
      for (int j = 1; j <= amount[i]; j++) {
        final key = '${p}_$j';
        final custom = _time(slots.str(key));
        if (custom == null && (next < 0 || next >= 1440)) {
          throw const FormatException('作息时间超出当日范围');
        }
        final span = custom ?? Span(next, next + duration);
        final gap = large && j == longAfter
            ? clock.integer('longBreak$cap', 20)
            : clock.integer('shortBreak', 10);
        next = span.end + gap.clamp(0, 60);
        final selected = overrides.containsKey(key)
            ? _time(overrides.str(key))
            : span;
        if (selected == null) throw const FormatException('星期作息时间无效');
        all.add(
          Lesson(all.length + 1, i, j, selected, limited(names.str(key), 12)),
        );
      }
    }
    return all;
  }

  void validate() {
    if (count == 0) throw const FormatException('至少保留一个节次');
    for (final item in [data, ...seasons]) {
      final source = item == data ? data : _effective(item);
      final overrides = object(item['weekdayTimes']);
      for (int d = 0; d <= 7; d++) {
        if (d > 0 && !overrides.containsKey('$d')) continue;
        final day = _lessons(source, d == 0 ? null : d);
        for (var i = 1; i < day.length; i++) {
          if (day[i].span.start < day[i - 1].span.end) {
            throw SectionOverlap(day[i - 1], day[i], d == 0 ? null : d);
          }
        }
      }
    }
  }

  Set<int> get customDays {
    final map = object(data['weekdayTimes']);
    return {
      for (int day = 1; day <= 7; day++)
        if (object(map['$day']).isNotEmpty) day,
    };
  }

  void setDay(int weekday, Json overrides) {
    if (weekday < 1 || weekday > 7) throw const FormatException('星期无效');
    final map = object(data['weekdayTimes']);
    if (overrides.isEmpty) {
      map.remove('$weekday');
    } else {
      map['$weekday'] = {...overrides};
    }
    data['weekdayTimes'] = map;
  }

  static List<Json> sortedBlocks(Json source) =>
      objects(source['specialBlocks'])..sort((a, b) {
        final delta = (parseHm(a.str('startTime')) ?? 1440).compareTo(
          parseHm(b.str('startTime')) ?? 1440,
        );
        return delta == 0
            ? a.str('endTime').compareTo(b.str('endTime'))
            : delta;
      });

  Json _timesFor(Json plan) => {
    for (final item in _lessons(plan, null)) item.key: item.span.toString(),
  };
  Json get _times => _timesFor(data);

  /// Exports always contain the base clock. Freeze implicit season clocks
  /// first, or on reload the base sectionTimes will override their start hours.
  List<Json> get exportedSeasons => _freezeSeasons(ScheduleJson.routine(data));

  List<Json> _freezeSeasons(Json cleaned) {
    final plans = cleaned['routines'] as List<Json>? ?? const <Json>[];
    for (final plan in plans) {
      plan['sectionTimes'] ??= _timesFor(_effective(plan));
    }
    return plans;
  }

  /// Opening the quick editor never changes the current timetable. Materialize
  /// inherited slots before editing the parameters used to generate new ones.
  void freezeTimes() {
    data['sectionTimes'] = _times;
    data['quickTimeEnabled'] = false;
  }

  void applyQuickTimes() {
    final computed = Routine({...data, 'quickTimeEnabled': true});
    computed.validate();
    data['sectionTimes'] = computed._times;
    data['quickTimeEnabled'] = false;
  }

  void setLesson(Lesson lesson, Span span, String name) {
    // Manual edits only change the chosen period. Materialize implicit
    // times before changing it so validation can flag an overlap instead
    // of moving every subsequent lesson, including after an overnight edit.
    data['sectionTimes'] = {..._times, lesson.key: span.toString()};
    data['sectionNames'] = {...object(data['sectionNames']), lesson.key: name};
    data['quickTimeEnabled'] = false;
  }

  Json toJson() {
    final cleaned = ScheduleJson.routine(data);
    return {
      ...cleaned,
      if (cleaned.containsKey('routines')) 'routines': _freezeSeasons(cleaned),
      if (cleaned.containsKey('specialBlocks'))
        'specialBlocks': sortedBlocks(cleaned),
      for (int i = 0; i < 3; i++) '${periodKeys[i]}Sections': counts[i],
      'sectionTimes': _times,
    };
  }
}
