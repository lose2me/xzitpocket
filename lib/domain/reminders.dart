import 'package:characters/characters.dart';

import 'agenda.dart';
import 'course_query.dart';
import 'messages.dart';
import 'reminder_sections.dart';
import 'countdown.dart';
import 'schedule.dart';
import 'schedule_target.dart';
import 'short_label.dart';
import 'teaching_span.dart';
import 'values.dart';
import 'widget_days.dart';

export 'short_label.dart';

/// Only a short, stable label is passed to Android. Omitting it gives the
/// platform chronometer priority, even while the app is suspended.
enum LiveSlot {
  course,
  location,
  countdown;

  static LiveSlot read(
    Json settings,
    String key, [
    LiveSlot fallback = course,
  ]) {
    final index = settings.integer(key, fallback.index);
    return index >= 0 && index < values.length ? values[index] : fallback;
  }

  String? criticalText(String title, String room) {
    if (this == countdown) return null;
    final caption = this == location && room.trim().isNotEmpty ? room : title;
    return caption.trim().characters.take(7).toString();
  }
}

class LiveAppearance {
  LiveAppearance(Json settings)
    : android = LiveSlot.read(settings, 'liveRight'),
      left = LiveSlot.read(
        settings,
        'islandLeft',
        settings.flag('compactRoom') ? LiveSlot.location : LiveSlot.course,
      ),
      right = LiveSlot.read(
        settings,
        'islandRight',
        settings.containsKey('compactRoom')
            ? LiveSlot.countdown
            : LiveSlot.location,
      ),
      inClass = LiveSlot.read(settings, 'islandInClass', LiveSlot.countdown);

  final LiveSlot android, left, right, inClass;
}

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
    return {
      'alarms': active,
      'promote': object(data['settings']).flag('activity'),
      'labels': object(data['widget'])['labels'],
    };
  }

  Json build({int daysAhead = 180, bool courseQueries = false}) {
    final span = TeachingSpan(schedule, agenda);
    final weekTitles = <String, String>{};
    final query = courseQueries
        ? CourseQuery(schedule, messages, settings, span)
        : null;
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
    final days = WidgetDays(settings, widget);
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
      final list = schedule.on(date, agenda: agenda);
      final classes = list.where((e) => e.course != null).toList();
      if (day < widgetDays) {
        if (day > 0 && day < horizon && day < widgetDays - 1) {
          final at = days.tomorrowAt(date, carry.followedBy(list));
          if (at != null) transitions.add(at.millisecondsSinceEpoch);
        }
        final week = schedule.weekAt(date);
        weekTitles[date.iso] = week < 1
            ? messages.tr('未开学')
            : span.onBreak(week)
            ? messages.tr('放假中')
            : messages.fmt('第%d周', [week]);
        query?.add(date, carry.followedBy(classes));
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
      late final lessons = schedule.lessonsOn(date);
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
            if (e.course != null) 'course': true,
            if (e.course != null && widget.flag('monet'))
              'courseTone': e.course!.tone,
            if (query != null && e.course != null && day < widgetDays)
              ...query.describe(e.course!),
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
        if (upcoming && (!sections.limited || sections.includes(e, lessons))) {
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
        'islandLeft': slots.left.index,
        'islandRight': slots.right.index,
        'islandInClass': slots.inClass.index,
        'focusMode': ClassFocusMode.read(settings).index,
      },
      'widget': {
        ...widget,
        'tomorrowAt': transitions,
        'weekTitles': weekTitles,
        'labels': {
          'today': messages.tr('今日'),
          'tomorrow': messages.tr('明日'),
          'week': messages.tr('第%d周'),
          'empty': messages.tr('暂无安排'),
          'emptyToday': messages.tr('今日暂无安排'),
          'emptyTomorrow': messages.tr('明日暂无安排'),
          'open': messages.tr('点击打开课程表'),
          'starts': messages.tr('上课'),
          'ends': messages.tr('下课'),
          'finished': messages.tr('已下课'),
          'inClass': messages.tr('正在上课'),
          'alertChannel': messages.tr('课程与日程提醒'),
          'liveChannel': messages.tr('课中提醒'),
        },
      },
      'courseQuery': ?query?.toJson(),
      'events': events,
      'alarms': alarms,
    };
  }
}
