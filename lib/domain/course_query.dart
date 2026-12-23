import 'course.dart';
import 'messages.dart';
import 'schedule.dart';
import 'values.dart';
import 'widget_days.dart';

/// Extra metadata for Android's local, read-only course queries. The titles,
/// rooms and teachers come from the display snapshot, never from a backup.
class CourseQuery {
  CourseQuery(this.schedule, this.messages, Json reminders)
    : policy = WidgetDays(reminders, const {'agenda': false}) {
    for (final c in schedule.courses) {
      for (final week in c.weeks) {
        if (week < first) first = week;
        if (week > last) last = week;
      }
    }
  }

  final Schedule schedule;
  final Messages messages;
  final WidgetDays policy;
  final Json dates = {};
  int first = 101, last = 0;

  Json describe(Course course) => {
    'id': limited(course.id, 128),
    'index': palette.indexOf(course.color),
    if (course.custom == null) ...{
      'first': course.first,
      'last': course.last,
      'section': course.first == course.last
          ? messages.fmt('第%d节', [course.first])
          : messages.fmt('第%d-%d节', [course.first, course.last]),
    },
  };

  void add(DateTime date, Iterable<Occurrence> classes) {
    final holiday = schedule.holidayOn(date);
    final target = holiday?.follow ?? date;
    final week = schedule.weekAt(target);
    final before = week < 1;
    final vacation =
        schedule.isPause(target) ||
        !before &&
            last > 0 &&
            (week < first || week > last || week > schedule.weeks);
    final change = policy.tomorrowAt(date, classes);
    dates[date.iso] = {
      'week': before
          ? messages.tr('未开学')
          : vacation
          ? messages.tr('放假中')
          : messages.fmt('第%d周', [week]),
      if (before || vacation || holiday?.workday == false)
        'empty': before ? messages.tr('未开学') : messages.tr('假期中，暂无课程'),
      'tomorrowAt': ?change?.millisecondsSinceEpoch,
    };
  }

  Json toJson() => {
    'dates': dates,
    'weekdays': [
      messages.tr('周一'),
      messages.tr('周二'),
      messages.tr('周三'),
      messages.tr('周四'),
      messages.tr('周五'),
      messages.tr('周六'),
      messages.tr('周日'),
    ],
    'remaining': messages.tr('%d分钟结束'),
    'finished': messages.tr('今日课程已上完'),
    'today': messages.tr('今日暂无课程'),
    'tomorrow': messages.tr('明日暂无课程'),
  };
}
