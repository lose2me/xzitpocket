import '../../domain/course.dart';
import '../../domain/routine.dart';
import '../../domain/schedule.dart';
import '../../domain/special.dart';
import '../../domain/values.dart';
import 'catalog.dart';

class ScheduleQuery {
  const ScheduleQuery(this.schedule, this.now, {this.privateDetails = false});
  final Schedule schedule;
  final DateTime now;
  final bool privateDetails;
  DateTime get today => now.date;

  Json call(String name, Json args) {
    final week = schedule.weekAt(today);
    switch (name) {
      case 'get_semester_info':
        return {
          'schedule': schedule.name,
          'week': week,
          'today': today.iso,
          'weekday': today.weekday,
          'classStart': schedule.start.iso,
          'totalWeeks': schedule.weeks,
          'courseCount': schedule.courses.length,
          'specialCourseCount': _blocks(today).length,
        };
      case 'get_courses_on_date':
        return _day(argumentDate(args, 'date', today));
      case 'get_week_courses':
        final selected = validInt(
          args.integer('week', week.clamp(1, schedule.weeks)),
          1,
          schedule.weeks,
        );
        return {
          'week': selected,
          'schedule': schedule.name,
          'days': [
            for (int i = 1; i <= 7; i++) _day(schedule.dateOf(selected, i)),
          ],
        };
      case 'get_next_class':
        for (int i = 0; i <= 7; i++) {
          final date = today.addDays(i);
          final next = schedule
              .on(date)
              .where((e) => e.start.isAfter(now))
              .firstOrNull;
          if (next != null) {
            return {
              'found': true,
              'date': date.iso,
              'week': next.week,
              'course': _event(next),
            };
          }
        }
        return {'found': false};
      case 'get_special_blocks':
        final d = argumentDate(args, 'date', today);
        final routine = schedule.routine.forDate(d);
        return {
          'date': d.iso,
          'schedule': schedule.name,
          if (routine['id'] != null) 'routine': routine['id'],
          'specialBlocks': _blocks(d),
        };
      case 'get_special_courses':
        final day = args.containsKey('day')
            ? validInt(args.integer('day'), 1, 7)
            : null;
        final blocks = _blocks(today).where((b) {
          final parts = objects(b['items']);
          return day == null ||
              parts.isEmpty ||
              parts.any(
                (item) =>
                    item.integer('startDay', 1) <= day &&
                    day <= item.integer('endDay', 7),
              );
        }).toList();
        return {'day': ?day, 'count': blocks.length, 'blocks': blocks};
      case 'search_courses':
        final q = args.str('query').trim().toLowerCase();
        if (q.isEmpty) throw const FormatException('搜索内容不能为空');
        bool matches(String text) => text.toLowerCase().contains(q);
        final results = schedule.courses.where(
          (c) => [
            c.title,
            c.room,
            if (privateDetails) ...[c.teacher, c.noteAt(week)],
          ].any(matches),
        );
        return {
          'courses': [
            for (final c in results.take(200))
              _course(c, week, c.range(schedule.routine.lessons(today, c.day))),
          ],
          'specialCourses': _blocks(today)
              .where(
                (b) =>
                    matches(b.str('name')) ||
                    objects(b['items']).any((p) => matches(p.str('name'))),
              )
              .toList(),
          'more': results.length > 200,
        };
      default:
        throw const FormatException('未知查询');
    }
  }

  Json _day(DateTime date) {
    final items = schedule.on(date);
    return {
      'date': date.iso,
      'weekday': date.weekday,
      'dayOfWeek': date.weekday,
      'week': schedule.weekAt(date),
      'schedule': schedule.name,
      'courses': [
        for (final e in items)
          if (e.course != null) _event(e),
      ],
      'specialCourses': [
        for (final e in items)
          if (e.course == null) _event(e),
      ],
    };
  }

  Json _event(Occurrence e) => e.course == null
      ? {
          'name': e.title,
          'startTime': hm(e.span.start),
          'endTime': hm(e.span.end),
          'dayOfWeek': e.date.weekday,
          'special': true,
        }
      : _course(e.course!, e.week, e.span);
  Json _course(Course c, int week, Span? span) => {
    'id': c.id,
    'name': c.title,
    'dayOfWeek': c.day,
    'weeks': weekLabel(c.weeks),
    if (c.custom == null) ...{
      'startSection': c.first,
      'endSection': c.last,
    } else
      'customTime': true,
    if (span != null) ...{
      'startTime': hm(span.start),
      'endTime': hm(span.end),
      'overnight': span.overnight,
    },
    if (c.room.isNotEmpty) 'location': c.room,
    if (privateDetails && c.teacher.isNotEmpty) 'teacher': c.teacher,
    if (privateDetails && c.noteAt(week).isNotEmpty) 'note': c.noteAt(week),
  };
  List<Json> _blocks(DateTime date) => [
    for (final block in Routine.sortedBlocks(schedule.routine.forDate(date)))
      {
        for (final key in ['id', 'startTime', 'endTime']) key: block[key],
        'name': block.blockTitle,
        'overnight': block.blockTime?.overnight ?? false,
        'items': [
          for (final item in objects(block['items']))
            {
              for (final key in ['id', 'name', 'startDay', 'endDay'])
                key: item[key],
            },
        ],
      },
  ];
}
