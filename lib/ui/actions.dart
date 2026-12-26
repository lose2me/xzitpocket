import 'package:flutter/services.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import '../domain/reschedule.dart';
import 'editor.dart';
import 'course_dialogs.dart';
import 'quick_actions.dart' show emptyActions, EmptyAction;
import 'details.dart';
import 'kit.dart';
export 'course_manager.dart';

Future<void> showEvents(
  BuildContext context,
  List<Occurrence> events,
  bool longPress, {
  Rect? anchor,
  ValueChanged<Occurrence>? onCopy,
  double heldProgress = 0,
}) async {
  final model = context.read;
  final choice = await showDetails(
    context,
    events,
    longPress: longPress,
    anchor: anchor,
    heldProgress: heldProgress,
  );
  if (choice == null || !context.mounted) return;
  final event = choice.event;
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
      await editEntry(context, Slot.fromDetails(event, model.schedule));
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
      if (course != null) {
        final all = await deleteCourse(context, event, anchor);
        if (all != null && context.mounted) model.remove(event, weekOnly: !all);
      } else if (event.agenda case final agenda?) {
        await deleteAgenda(context, agenda);
      }
    case EntryAction.copy:
      if (course == null) return;
      onCopy?.call(event);
      context.toast('已复制', brief: true);
  }
}

Future<String?> showEmptySlot(
  BuildContext context,
  Slot slot,
  Rect anchor, {
  required Occurrence? copied,
  required ValueChanged<Slot> onCreate,
}) async {
  final m = context.read;
  final schedule = m.schedule;
  if (m.prefs.flag('haptic', true)) HapticFeedback.selectionClick();
  final action = await emptyActions(
    context,
    anchor,
    m.style,
    canPaste: copied != null,
  );
  if (action == null || !context.mounted || m.schedule != schedule) return null;
  if (action == EmptyAction.add) {
    onCreate(slot);
    return null;
  }
  final all = await pasteRange(context, copied!.title, anchor);
  if (all == null || !context.mounted || m.schedule != schedule) return null;
  try {
    final copy = schedule.planPaste(
      copied,
      slot.date,
      slot.lesson!.index,
      allWeeks: all,
    );
    m.upsert(copy);
    return copy.id;
  } on FormatException catch (e) {
    context.toast(e.message, brief: true);
    return null;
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
    context.toast(e.message, brief: true);
    return null;
  }
}
