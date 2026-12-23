import 'dart:math' as math;
import 'package:flutter/physics.dart';
import '../domain/course.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'schedule_card.dart';
import 'kit.dart';
import 'app_theme.dart';

import 'quick_actions.dart';
import 'agenda_marks.dart';
import 'card_overlay.dart';
export 'quick_actions.dart' show EntryAction;

part 'overlap.dart';
part 'detail_stage.dart';

typedef EntryChoice = ({Occurrence event, EntryAction action});

/// Each open card owns an edit buffer. Switching between one-week and
/// semester notes doesn't discard either draft or change another class.
class _Notes {
  _Notes(Course original, this.week)
    : all = original.note,
      local = original.weekNotes[week] ?? '',
      only = original.weekNotes.containsKey(week) || original.note.isEmpty;
  _Notes.agenda(this.all) : week = 0, only = false, local = '';
  final int week;
  String all, local;
  bool only;
  bool localChanged = false, allChanged = false;
  String get text => only ? local : all;
  set text(String value) {
    if (only) {
      localChanged = true;
      local = value;
    } else {
      allChanged = true;
      all = value;
    }
  }

  Course applyTo(Course current) {
    final notes = {...current.weekNotes};
    if (localChanged) {
      if (local.trim().isEmpty) {
        notes.remove(week);
      } else {
        notes[week] = local.trim();
      }
    }
    return current.copy(
      note: allChanged ? all.trim() : current.note,
      weekNotes: notes,
    );
  }
}

Future<EntryChoice?> showDetails(
  BuildContext context,
  List<Occurrence> events, {
  required bool longPress,
  Rect? anchor,
}) async {
  if (events.isEmpty) return null;
  final m = context.read;
  final schedule = m.schedule;
  final notes = <Occurrence, _Notes>{
    for (final e in events)
      if (e.agenda case final agenda?)
        e: _Notes.agenda(agenda.note)
      else if (e.course != null && schedule.name == e.source && e.week >= 1)
        e: _Notes(e.course!, e.week),
  };
  final selected = events.first;
  final quick = longPress && events.length == 1 && notes.containsKey(selected);
  if (quick) {
    final action = await quickActions(
      context,
      anchor: anchor,
      canCopy: selected.course != null,
      preview: ScheduleCard(
        block: Block([selected], 0, anchor?.height ?? 0),
        style: m.style,
        wallpaper: false,
        textScale: MediaQuery.sizeOf(context).width >= 680 ? 1.12 : 1,
      ),
    );
    if (action == null || !context.mounted || m.schedule != schedule) {
      return null;
    }
    return (event: selected, action: action);
  }
  final result = await showCardOverlay<EntryChoice>(
    context,
    (c) => _DetailStage(
      events: events,
      drafts: notes,
      anchoredAt: anchor,
      longPress: longPress,
    ),
    anchorPoint: anchor?.center,
    duration: const Duration(milliseconds: 509),
  );
  if (!context.mounted || m.schedule != schedule) return null;
  for (final entry in notes.entries) {
    final draft = entry.value;
    if (!draft.localChanged && !draft.allChanged) continue;
    if (entry.key.agenda != null) {
      final agenda = m.library.agenda
          .where((a) => a.id == entry.key.id)
          .firstOrNull;
      if (agenda != null) m.setAgenda(agenda.withNote(draft.text.trim()));
      continue;
    }
    final current = schedule.courses
        .where((item) => item.id == entry.key.id)
        .firstOrNull;
    if (current != null) m.upsert(draft.applyTo(current));
  }
  return result;
}

class _DetailCard extends StatefulWidget {
  const _DetailCard({
    required this.event,
    required this.notes,
    required this.onAction,
    required this.showActions,
    required this.reveal,
    required this.surface,
    required this.tint,
  });
  final Occurrence event;
  final _Notes? notes;
  final ValueChanged<EntryAction> onAction;
  final bool showActions;
  final Animation<double> reveal;
  final Color surface, tint;
  @override
  State<_DetailCard> createState() => _DetailCardState();
}

class _DetailCardState extends State<_DetailCard> {
  final focus = FocusNode();
  late final controller = TextEditingController(text: widget.notes?.text);
  @override
  void initState() {
    super.initState();
    focus.addListener(_update);
  }

  void _update() => setState(() {});
  @override
  void dispose() {
    focus.removeListener(_update);
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final course = e.course;
    final agenda = e.agenda;
    final draft = widget.notes;
    final own = draft != null;
    final tint = widget.tint;
    final ink = Color.lerp(
      tint,
      context.dark ? Colors.white : Colors.black,
      context.dark ? .36 : .15,
    )!;
    final chip = tint.withValues(alpha: .13);
    final info = [
      course == null ? context.timeSpan(e.span) : context.section(course),
      if (e.room.isNotEmpty) e.room,
      if (e.teacher.isNotEmpty) e.teacher,
      if (agenda?.seat?.isNotEmpty == true) e.seatOf(context),
    ].join(' ');
    final badge = course == null
        ? context.fmt('%d月%d日', [e.date.month, e.date.day])
        : context.weeks(course.weeks);
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (agenda?.exam == true) ...[
                ExamTicket(tint: tint),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(e.title, style: heading.copyWith(color: ink)),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.min(
                    190,
                    MediaQuery.sizeOf(context).width * .35,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: chip,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  info,
                  style: TextStyle(
                    fontSize: 14,
                    color: ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (own)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(44, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => widget.onAction(EntryAction.edit),
                  child: Text(context.tr('编辑')),
                ),
            ],
          ),
          if (e.inactive || e.cancelled)
            Text(
              context.tr(e.cancelled ? '本日停课' : '非本周课程'),
              style: TextStyle(color: ink),
            ),
          if (draft != null)
            Container(
              margin: const EdgeInsets.only(top: 3),
              decoration: BoxDecoration(
                color: (focus.hasFocus ? context.accent : context.ink)
                    .withValues(alpha: .06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      focusNode: focus,
                      controller: controller,
                      maxLength: 50,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.done,
                      onChanged: (s) => draft.text = s,
                      style: TextStyle(fontSize: 14, color: context.ink),
                      decoration: InputDecoration(
                        hintText: context.tr(
                          focus.hasFocus ? '临时通知、要带的东西…' : '添加备注',
                        ),
                        isDense: true,
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  if (focus.hasFocus && course != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: NexioPress(
                        onTap: () {
                          setState(() {
                            draft.only = !draft.only;
                            controller.text = draft.text;
                            controller.selection = TextSelection.collapsed(
                              offset: controller.text.length,
                            );
                          });
                          focus.requestFocus();
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.accent.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          child: Text(
                            draft.only
                                ? context.fmt('仅第%d周', [e.week])
                                : context.tr('所有周'),
                            style: TextStyle(
                              fontSize: 12,
                              color: context.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            )
          else if (e.note.isNotEmpty)
            Text(e.note, style: TextStyle(color: ink)),
          if (!own && course != null)
            NexioTile(
              e.source,
              onTap: () => widget.onAction(EntryAction.select),
            ),
          if (widget.showActions && own)
            Wrap(
              children: [
                if (course != null)
                  TextButton(
                    onPressed: () => widget.onAction(EntryAction.copy),
                    child: Text(context.tr('复制课程')),
                  ),
                TextButton(
                  onPressed: () => widget.onAction(EntryAction.delete),
                  child: Text(context.tr('删除')),
                ),
              ],
            ),
        ],
      ),
    );
    return Material(
      color: widget.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(22)),
      child: FadeTransition(
        opacity: widget.reveal,
        child: agenda?.exam == false
            ? AgendaStripe(color: tint, child: body)
            : body,
      ),
    );
  }
}
