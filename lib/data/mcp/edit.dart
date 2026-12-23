import '../../domain/course.dart';
import '../../domain/plans.dart';
import '../../domain/reschedule.dart';
import '../../domain/schedule.dart';
import '../../domain/values.dart';
import 'catalog.dart';

/// Operates on an isolated preview. The live schedule is replaced as a unit
/// only after a second call identifies this exact preview.
class ScheduleEdit {
  ScheduleEdit(this.s, this.today, this.args);
  final Schedule s;
  final DateTime today;
  final Json args;

  String run(String action) => switch (action) {
    'add_course' || 'delete_course' || 'update_course' => _course(action),
    'cancel_class_on_date' || 'move_course_occurrence' => _occurrence(action),
    'add_holiday' || 'remove_holiday' => _holiday(action),
    'set_semester_info' => _semester(),
    'add_special_course' ||
    'update_special_course' ||
    'delete_special_course' => _special(action),
    _ => throw const FormatException('不支持的操作'),
  };

  bool _matches(Course c) =>
      (!args.containsKey('course_id') || args.str('course_id') == c.id) &&
      (!args.containsKey('course_name') || args.str('course_name') == c.name) &&
      (!args.containsKey('from_day_of_week') ||
          args.integer('from_day_of_week') == c.day);

  void _checkCount(int count, {bool allowAll = false}) {
    if (count == 0) throw const FormatException('未找到对应的记录');
    if (count > 1 && !allowAll && !args.flag('all')) {
      throw const FormatException('找到多个结果，请指定编号');
    }
  }

  Course _make(Course? old) {
    final name = args.str('name', old?.name ?? '').trim();
    if (name.isEmpty || name.length > 200) {
      throw const FormatException('请填写课程名称');
    }
    final day = validInt(args.integer('day_of_week', old?.day ?? 0), 1, 7);
    final hasTime =
        args.containsKey('start_time') || args.containsKey('end_time');
    final numbered =
        args.containsKey('start_section') || args.containsKey('end_section');
    if (hasTime && numbered) throw const FormatException('请在节次与自定义时间中选择一种');
    final custom = hasTime
        ? Span.parse(
            "${args.str('start_time')}-${args.str('end_time')}",
            overnight: true,
          )
        : numbered
        ? null
        : old?.custom;
    if (hasTime && (custom == null || custom.duration >= 1440)) {
      throw const FormatException('请检查自定义时间');
    }
    final first = custom == null
        ? validInt(
            args.integer('start_section', old?.first ?? 0),
            1,
            s.routine.count,
          )
        : 1;
    final last = custom == null
        ? validInt(
            args.integer(
              'end_section',
              first + (old == null ? 0 : old.last - old.first),
            ),
            first,
            s.routine.count,
          )
        : 1;
    final type = validInt(args.integer('week_type'), 0, 2);
    final base = args.containsKey('weeks')
        ? numbers(args['weeks'])
        : old != null && !args.containsKey('week_type')
        ? old.weeks
        : [for (int i = 1; i <= s.weeks; i++) i];
    final weeks = base
        .where((w) => type == 0 || (type == 1) == w.isOdd)
        .toSet();
    if (weeks.isEmpty || base.any((n) => n < 1 || n > s.weeks)) {
      throw const FormatException('请检查周次');
    }
    return Course(
      id: old?.id,
      name: name,
      day: day,
      weeks: weeks,
      first: first,
      last: last,
      custom: custom,
      room: limited(args.str('location', old?.room ?? ''), 200),
      teacher: limited(args.str('teacher', old?.teacher ?? ''), 150),
      note: limited(args.str('note', old?.note ?? '')),
      weekNotes: old?.weekNotes ?? {},
      color: old?.color ?? palette[s.courses.length % palette.length],
    );
  }

  String _course(String action) {
    String label(Course c) =>
        '${c.title} 周${days[c.day - 1]} ${c.section} ${weekLabel(c.weeks)}';
    if (action == 'add_course') {
      final c = _make(null);
      s.courses.add(c);
      return '添加 ${label(c)}';
    }
    if (args.str('course_id').isEmpty && args.str('course_name').isEmpty) {
      throw const FormatException('请指定课程编号或名称');
    }
    final items = s.courses.where(_matches).toList();
    _checkCount(items.length);
    final changes = <String>[];
    for (final old in items) {
      if (action == 'delete_course') {
        s.courses.remove(old);
        changes.add('删除 ${label(old)}');
      } else {
        final next = _make(old);
        s.courses[s.courses.indexOf(old)] = next;
        changes.add('${label(old)} → ${label(next)}');
      }
    }
    return changes.join('\n');
  }

  String _occurrence(String action) {
    final move = action == 'move_course_occurrence';
    final from = argumentDate(args, move ? 'from_date' : 'date');
    final to = move ? argumentDate(args, 'to_date') : null;
    if (s.holidayOn(from)?.follow != null ||
        to != null && s.holidayOn(to) != null) {
      throw const FormatException('请先检查两天的调休安排，避免影响其他日期');
    }
    final list = s
        .on(from)
        .where((e) => e.course != null && _matches(e.course!))
        .toList();
    _checkCount(list.length, allowAll: !move);
    for (final e in list) {
      s.replaceMeeting(
        e,
        destination: to,
        first: args['start_section'] as int?,
        last: args['end_section'] as int?,
      );
    }
    return '${from.iso} ${list.map((e) => e.title).join('、')} ${to == null ? '停课' : '移至 ${to.iso}'}';
  }

  String _holiday(String action) {
    if (action == 'add_holiday') {
      final start = argumentDate(args, 'start_date');
      final end = argumentDate(args, 'end_date', start);
      if (end.isBefore(start) || end.daysFrom(start) > 366) {
        throw const FormatException('假期范围有误');
      }
      final holiday = Holiday(start, end, limited(args.str('name', '假期')));
      s.holidays.add(holiday);
      return '添加 ${holiday.name} ${start.iso} 至 ${end.iso}';
    }
    final date = args.containsKey('date') ? argumentDate(args, 'date') : null;
    final name = args.str('name');
    if (date == null && name.isEmpty) throw const FormatException('请指定假期名称或日期');
    final list = s.holidays
        .where(
          (h) =>
              (date == null || h.covers(date)) &&
              (name.isEmpty || h.name == name),
        )
        .toList();
    _checkCount(list.length);
    s.holidays.remove(list.single);
    return '移除 ${list.single.name} ${list.single.start.iso} 至 ${list.single.end.iso}';
  }

  String _semester() {
    s.weeks = validInt(args.integer('total_weeks', s.weeks), 1, 100);
    if (s.courses.any((c) => c.weeks.any((w) => w > s.weeks))) {
      throw const FormatException('缩短学期会隐藏已有课程');
    }
    if (args.containsKey('current_week')) {
      if (args.containsKey('class_start')) {
        throw const FormatException('开学日期与当前周每次只修改一项');
      }
      s.setCurrentWeek(
        validInt(args.integer('current_week'), 1, s.weeks),
        today,
      );
    } else {
      s.start = argumentDate(args, 'class_start', s.start);
    }
    return '开学日 ${s.start.iso}，共 ${s.weeks} 周';
  }

  String _special(String action) {
    final plans = s.routine.plans;
    final active = s.routine.forDate(today);
    final plan = plans.length == 1
        ? plans.first
        : plans.firstWhere(
            (p) =>
                p['effectiveMonth'] == active['effectiveMonth'] &&
                p['effectiveDay'] == active['effectiveDay'],
          );
    final blocks = objects(active['specialBlocks']);
    final add = action == 'add_special_course',
        delete = action == 'delete_special_course';
    final old = <String, dynamic>{};
    if (!add) {
      if (!args.containsKey('block_id') && args.str('block_name').isEmpty) {
        throw const FormatException('请指定特殊课程');
      }
      final list = blocks
          .where(
            (b) => args.containsKey('block_id')
                ? b['id'] == args['block_id']
                : b.str('name') == args.str('block_name'),
          )
          .toList();
      _checkCount(list.length);
      old.addAll(list.single);
      blocks.remove(list.single);
    }
    final id = old['id'] ?? DateTime.now().microsecondsSinceEpoch;
    final name = limited(args.str('name', old.str('name')));
    final time = Span.parse(
      "${args.str('start_time', old.str('startTime'))}-${args.str('end_time', old.str('endTime'))}",
    );
    if (time == null || name.isEmpty) {
      throw const FormatException('请检查特殊课程的名称或时间');
    }
    final entries = <int, String>{};
    if (args.containsKey('days')) {
      for (final d in numbers(args['days'])) {
        entries[validInt(d, 1, 7)] = args.str('item_name', name);
      }
    } else {
      final oldItems = objects(old['items']);
      for (int day = 1; day <= 7; day++) {
        final item = oldItems
            .where(
              (p) =>
                  day >= p.integer('startDay', 1) &&
                  day <= p.integer('endDay', 7),
            )
            .firstOrNull;
        if (item != null || oldItems.isEmpty) {
          entries[day] = item?.str('name', name) ?? name;
        }
      }
      if (args.containsKey('day_of_week')) {
        final day = validInt(args.integer('day_of_week'), 1, 7);
        if (delete) {
          entries.remove(day);
        } else {
          entries[day] = args.str('item_name', name);
        }
      } else if (delete) {
        entries.clear();
      }
    }
    if (entries.isNotEmpty) {
      final parts = <Json>[];
      for (int d = 1; d <= 7; d++) {
        if (!entries.containsKey(d)) continue;
        final label = limited(entries[d]!);
        if (label.isEmpty) throw const FormatException('请填写时段名称');
        if (parts.isNotEmpty &&
            parts.last['name'] == label &&
            parts.last['endDay'] == d - 1) {
          parts.last['endDay'] = d;
        } else {
          parts.add({
            'id': DateTime.now().microsecondsSinceEpoch + d,
            'name': label,
            'startDay': d,
            'endDay': d,
          });
        }
      }
      blocks.add({
        ...old,
        'id': id,
        'name': name,
        'startTime': hm(time.start),
        'endTime': hm(time.end),
        'items': parts,
      });
    }
    plan['specialBlocks'] = blocks;
    if (s.routine.seasons.isEmpty) {
      s.routine.data['specialBlocks'] = blocks;
    } else {
      s.routine = s.routine.withPlans(plans);
    }
    return '${delete
        ? '移除'
        : add
        ? '添加'
        : '更新'} $name ${time.label}，保留星期 ${entries.keys.join('、')}';
  }
}
