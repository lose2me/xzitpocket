import 'agenda.dart';
import 'course_query.dart';
import 'live_appearance.dart';
import 'messages.dart';
import 'reminder_sections.dart';
import 'countdown.dart';
import 'schedule.dart';
import 'schedule_target.dart';
import 'short_label.dart';
import 'teaching_span.dart';
import 'values.dart';
import 'widget_days.dart';

export 'live_appearance.dart';
export 'short_label.dart';

/// Existing installations used 0 for priority, 1 for alarms and 2 for silence
/// including alarms. A new ring-only mute must never reinterpret a saved rule.
enum ClassFocusMode {
  priority,
  alarms,
  total,
  silent;

  static ClassFocusMode read(Json settings) {
    final saved = settings.integer('focusMode', -1);
    if (saved >= 0 && saved < values.length) return values[saved];
    return settings.flag('dnd') ? priority : silent;
  }
}

/// A single expansion drives all platform schedulers. Agenda reminders remain
/// independent of the switch for course reminders and are never rescheduled
/// for a holiday. Alarms include their intended destination when tapped.
class ReminderPlan {
  const ReminderPlan({
    required this.schedule,
    required this.settings,
    required this.widget,
    required this.now,
    this.agenda = const [],
    this.messages = const Messages(),
  });
  final Messages messages;
  final Schedule schedule;
  final Json settings, widget;
  final DateTime now;
  final List<Agenda> agenda;

  /// A manual repost must never replay start, end, agenda or summary alerts.
  /// Use the same interval IDs, cutoffs and translated labels as normal delivery.
  Json? currentLive() {
    final data = build(daysAhead: 2);
    final instant = now.millisecondsSinceEpoch;
    final active = objects(data['alarms'])
        .where(
          (a) =>
              a.str('kind') == 'live' &&
              a.integer('time') <= instant &&
              instant < a.integer('end'),
        )
        .toList();
    if (active.isEmpty) return null;
    final options = object(data['settings']);
    return {
      'alarms': active,
      'promote': options.flag('activity'),
      'superIsland': ?options['superIsland'],
      'labels': object(data['widget'])['labels'],
    };
  }

  Json build({int daysAhead = 180, bool courseQueries = false}) {
    final span = TeachingSpan(schedule, agenda);
    final weekTitles = <String, String>{};
    final emptyDays = <String, String>{};
    final query = courseQueries ? CourseQuery(messages, settings, span) : null;
    final labels = ShortLabel(settings, messages);
    final slots = LiveAppearance(settings);
    final enabled = settings.flag('enabled');
    final upcoming = settings.flag('next', true);
    final sections = ReminderSections(settings, schedule.routine.count);
    final live = settings.flag('live', true);
    final before = settings.integer('before', 20).clamp(0, 180);
    final timing = InClassTiming.read(settings);
    final events = <Json>[], alarms = <Json>[];
    final start = now.date.addDays(-1);
    final days = WidgetDays(settings, showAgenda: widget.flag('agenda'));
    const widgetDays = 47;
    final transitions = <int>[];
    Iterable<Occurrence> carry = const [];
    final horizon = daysAhead.clamp(2, 366);
    void add(
      String kind,
      DateTime when,
      String title,
      String body, {
      required String target,
      String? identity,
      String? room,
      String? courseTitle,
      DateTime? begins,
      DateTime? phaseStart,
      String? leadTitle,
      String? startsTitle,
      DateTime? end,
      int color = 0xff3482ff,
    }) {
      if (when.isBefore(now.subtract(const Duration(minutes: 2))) &&
          !(kind == 'live' && end != null && end.isAfter(now)) &&
          !(kind == 'next' &&
              begins != null &&
              begins.isAfter(now) &&
              settings.flag('activity', true))) {
        return;
      }
      if (alarms.length >= 30000) throw const FormatException('提醒数量过多');
      alarms.add({
        'kind': kind,
        'identity': ?identity,
        'room': ?room,
        'courseTitle': ?courseTitle,
        if (courseTitle != null)
          'criticalText': ?slots.android.criticalText(courseTitle, room ?? ''),
        'begins': ?begins?.millisecondsSinceEpoch,
        'phaseStart': ?phaseStart?.millisecondsSinceEpoch,
        'leadTitle': ?leadTitle,
        'startsTitle': ?startsTitle,
        'time': when.millisecondsSinceEpoch,
        'title': title,
        'body': body,
        'target': target,
        'color': color,
        if (end != null) 'end': end.millisecondsSinceEpoch,
      });
    }

    for (int day = 0; day <= horizon; day++) {
      final date = start.addDays(day);
      final current = schedule.day(date);
      final list = current.entries(agenda: agenda);
      final classes = list.where((e) => e.course != null).toList();
      if (day < widgetDays) {
        if (day > 0 && day < horizon && day < widgetDays - 1) {
          final at = days.tomorrowAt(date, carry.followedBy(list));
          if (at != null) transitions.add(at.millisecondsSinceEpoch);
        }
        final week = current.actualWeek;
        final vacation = span.onBreak(week);
        weekTitles[date.iso] = week < 1
            ? messages.tr('未开学')
            : vacation
            ? messages.tr('放假中')
            : messages.fmt('第%d周', [week]);
        if (week < 1) {
          emptyDays[date.iso] = messages.tr('学期暂未开始');
        } else if (vacation || current.isPause) {
          emptyDays[date.iso] = messages.tr('假期中，暂无课程');
        }
        query?.add(current, carry.followedBy(classes));
        carry = list.where((e) => e.span.overnight);
      }
      if (days.summary != null && classes.isNotEmpty) {
        final minute = days.summary!;
        add(
          'summary',
          date.addDays(-1).at(minute),
          messages.fmt('明天有 %d 门课', [classes.length]),
          classes
              .map((e) => '${hm(e.span.start)} ${e.title} ${e.room}'.trim())
              .join('\n'),
          target: ScheduleTarget(date, week: true).route,
        );
      }
      final target = ScheduleTarget(date).route;
      for (final e in list) {
        final agenda = e.agenda;
        final title = labels.course(e.title);
        final room = labels.room(e.room);
        String describe(Span span) => [
          '${hm(span.start)}–${hm(span.end)}',
          if (room.isNotEmpty) room,
          if (settings.flag('teacher', true) && e.teacher.isNotEmpty) e.teacher,
          if (agenda?.seat?.isNotEmpty == true)
            messages.fmt('座位 %s', [agenda!.seat!]),
        ].join(' ');
        final details = describe(e.span);
        if ((day < widgetDays && days.includes(e)) ||
            (enabled && settings.flag('dnd') && e.course != null)) {
          if (events.length >= 30000) throw const FormatException('课表项目过多');
          events.add({
            ...e.display(showTeacher: widget.flag('teacher', true)),
            'compactTitle': title,
            'compactRoom': room,
            if (agenda != null) 'agenda': true,
            if (e.course case final course?) ...{
              'course': true,
              if (widget.flag('monet')) 'courseTone': course.tone,
              if (day < widgetDays && course.custom == null)
                'section': course.first == course.last
                    ? messages.fmt('第%d节', [course.first])
                    : messages.fmt('第%d-%d节', [course.first, course.last]),
              if (query != null && day < widgetDays) ...query.describe(course),
            },
            if (agenda?.exam == true) 'exam': true,
          });
        }
        if (agenda != null) {
          final minutes = agenda.reminder;
          if (minutes != null && minutes >= 0) {
            add(
              'agenda',
              e.start.subtract(
                Duration(
                  minutes: minutes.clamp(0, Agenda.maxReminderDays * 1440),
                ),
              ),
              e.title,
              details,
              target: target,
              identity: e.id,
              end: e.end,
              color: e.color,
            );
          }
          continue;
        }
        if (!enabled || e.course == null) continue;
        if (upcoming &&
            (!sections.limited || sections.includes(e, current.lessons))) {
          final starts = messages.fmt('开始上课 %s', [title]);
          String lead(Object minutes) =>
              messages.fmt('%d 分钟后上课 %s', [minutes, title]);
          add(
            'next',
            e.start.subtract(Duration(minutes: before)),
            before == 0 ? starts : lead(before),
            details,
            begins: e.start,
            courseTitle: title,
            room: room,
            leadTitle: lead('%d'),
            startsTitle: starts,
            target: target,
            identity: e.id,
            end: e.end,
            color: e.color,
          );
        }
        if (live && !timing.atEnd) {
          for (final phase in Countdown.intervals(
            e,
            schedule.routine,
            perSection: settings.flag('perSection'),
          )) {
            final begin = e.date.at(phase.span.start);
            final end = e.date.at(phase.span.end);
            if (!end.isAfter(now)) continue;
            final at = !timing.beforeEnd || phase.isBreak
                ? begin
                : end.subtract(Duration(minutes: timing.minutes));
            final caption = switch (phase.section) {
              null => title,
              0 => messages.fmt('课间休息 %s', [title]),
              final n => messages.fmt('第%d节 %s', [n, title]),
            };
            add(
              'live',
              at.isBefore(begin) ? begin : at,
              caption,
              describe(phase.span),
              room: room,
              courseTitle: title,
              target: target,
              identity: e.id,
              phaseStart: begin,
              end: end,
              color: e.color,
            );
          }
        }
        if (settings.flag('finish') || (live && timing.atEnd)) {
          add(
            'finish',
            e.end,
            messages.fmt('下课了 %s', [title]),
            details,
            target: target,
            identity: e.id,
            color: e.color,
          );
        }
      }
    }
    alarms.sort((a, b) => a.integer('time').compareTo(b.integer('time')));
    return {
      'settings': {
        'enabled': enabled,
        'dnd': enabled && settings.flag('dnd'),
        'activity': enabled && settings.flag('activity', true),
        'inClass': live,
        'superIsland': ?slots.xiaomi(messages.tr),
        'islandLeft': slots.left.index,
        'islandRight': slots.right.index,
        'islandInClass': slots.inClass.index,
        'focusMode': ClassFocusMode.read(settings).index,
      },
      'widget': {
        ...widget,
        'tomorrowAt': transitions,
        'weekTitles': weekTitles,
        'weekdays': messages.weekdays,
        if (emptyDays.isNotEmpty) 'emptyDays': emptyDays,
        'labels': {
          'today': messages.tr('今日'),
          'nextDay': messages.tr('明天'),
          'tomorrowTitle': days.showAgenda
              ? messages.tr('明天')
              : messages.tr('明日课程'),
          'done': days.showAgenda
              ? messages.tr('今日安排已结束')
              : messages.tr('今日课程已上完'),
          'more': days.showAgenda
              ? messages.tr('还有%d项安排')
              : messages.tr('还有%d节课'),
          'noMore': days.showAgenda
              ? messages.tr('没有其他安排')
              : messages.tr('没有其他课程'),
          'tomorrow': messages.tr('明日'),
          'week': messages.tr('第%d周'),
          'empty': messages.tr('暂无安排'),
          'emptyToday': days.showAgenda
              ? messages.tr('今日暂无安排')
              : messages.tr('今日无课'),
          'emptyTomorrow': days.showAgenda
              ? messages.tr('明日暂无安排')
              : messages.tr('明日无课'),
          'open': messages.tr('点击打开课程表'),
          'starts': messages.tr('上课'),
          'ends': messages.tr('下课'),
          'finished': messages.tr('已下课'),
          'inClass': messages.tr('正在上课'),
          ...notificationLabels(messages.tr),
        },
      },
      'courseQuery': ?query?.toJson(),
      'events': events,
      'alarms': alarms,
    };
  }
}
