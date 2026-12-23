import 'package:flutter/services.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import '../domain/reschedule.dart';
import 'editor.dart';
import 'details.dart';
import 'kit.dart';
export 'course_manager.dart';

Future<void> showEvents(
  BuildContext context,
  List<Occurrence> events,
  bool longPress, {
  Rect? anchor,
}) async {
  final model = context.read;
  final choice = await showDetails(
    context,
    events,
    longPress: longPress,
    anchor: anchor,
  );
  if (choice == null || !context.mounted) return;
  final event = choice.event;
  final title = event.title;
  final course = event.course == null
      ? null
      : model.schedule.courses.where((c) => c.id == event.id).firstOrNull;
  switch (choice.action) {
    case EntryAction.select:
      final schedule = model.library.schedules
          .where((s) => s.name == event.source)
          .firstOrNull;
      if (schedule != null) model.select(schedule);
    case EntryAction.add:
      final lessons = model.schedule.routine.lessons(event.date);
      final first = course?.first;
      await editEntry(
        context,
        first != null && first <= lessons.length && course?.custom == null
            ? Slot(event.date, lesson: lessons[first - 1])
            : Slot(event.date, span: event.span),
        kind: event.agenda != null ? EntryKind.agenda : EntryKind.course,
      );
    case EntryAction.edit:
      final agenda = event.agenda == null
          ? null
          : model.library.agenda.where((a) => a.id == event.id).firstOrNull;
      await editEntry(
        context,
        Slot(event.date),
        course: course,
        agenda: agenda,
      );
    case EntryAction.delete:
      final all =
          course != null &&
              course.weeks.length > 1 &&
              course.weeks.contains(event.week)
          ? await choose(context, '删除课程', {
              false: context.fmt('仅删除第%d周', [event.week]),
              true: '删除全部周',
            })
          : true;
      if (all == null || !context.mounted) return;
      if (await confirm(
        context,
        '确认删除',
        context.fmt(all ? '确定删除「%s」吗？' : '确定删除「%s」的本周安排吗？', [title]),
        ok: '删除',
        destructive: true,
      )) {
        model.remove(event, weekOnly: !all);
      }
    case EntryAction.copy:
      final day = await pickDate(context, event.date, help: '复制到日期');
      if (day == null || !context.mounted || course == null) return;
      final week = model.schedule.weekAt(day);
      if (week < 1 || week > model.schedule.weeks) {
        context.toast('所选日期不在本学期');
        return;
      }
      final copy = course.copy(
        id: newId(),
        day: day.weekday,
        weeks: [week],
        weekNotes: {
          if (course.weekNotes.containsKey(event.week))
            week: course.weekNotes[event.week]!,
        },
      );
      await editEntry(context, Slot(day), course: copy);
  }
}

String? moveEntry(BuildContext context, Occurrence event, Slot slot) {
  final m = context.read;
  try {
    final moved = m.schedule.moveMeeting(
      event,
      slot.date,
      first: slot.lesson?.index,
      last: slot.last,
      time: slot.span,
    );
    if (moved == null) return null;
    m.changed();
    if (m.prefs.flag('haptic', true)) HapticFeedback.selectionClick();
    return moved.id;
  } on FormatException catch (e) {
    context.toast(e.message);
    return null;
  }
}
