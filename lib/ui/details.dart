import 'dart:math' as math;
import 'package:flutter/physics.dart';
import '../domain/course.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'chrome.dart';
import 'schedule_card.dart';
import 'kit.dart';
import 'course_label.dart';

import 'quick_actions.dart';
import 'agenda_marks.dart';
import 'card_overlay.dart';
import 'card_origins.dart';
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
  double heldProgress = 0,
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
      canCopy: _canCopy(selected, m.style),
      progress: heldProgress,
      measured: m.style.flag('timeline') || selected.course?.custom != null,
      preview: ScheduleCard(
        block: Block([selected], 0, anchor?.height ?? 0),
        style: visibleScheduleStyle(context, m.style),
        wallpaper:
            m.style.str('wallpaper').isNotEmpty &&
            m.style.flag('cardGlass', true),
        floating: true,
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
    onPushed: (route) => CardOrigins.expand(context, events, route),
    anchorPoint: anchor?.center,
    // Once the source has faded, let the moving cards composite directly.
    fade: const Interval(0, .24, curve: Curves.easeOutQuad),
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

bool _canCopy(Occurrence e, Json style) =>
    e.course != null &&
    e.course!.custom == null &&
    !e.inactive &&
    !e.cancelled &&
    !style.flag('timeline');

class _DetailCard extends StatelessWidget {
  const _DetailCard({
    required this.event,
    required this.conflict,
    required this.notes,
    required this.onAction,
    required this.showActions,
    required this.reveal,
    required this.style,
    required this.paint,
  });
  final Occurrence event;
  final _Notes? notes;
  final ValueChanged<EntryAction> onAction;
  final bool showActions, conflict;
  final Animation<double> reveal;
  final Json style;
  final ScheduleCardPaint paint;
  @override
  Widget build(BuildContext context) {
    final e = event;
    final course = e.course;
    final agenda = e.agenda;
    final draft = notes;
    final own = draft != null;
    final tint = paint.tint;
    final ink = paint.ink;
    final chip = ink.withValues(alpha: .13);
    final time = course == null
        ? context.timeSpan(e.span)
        : context.section(course);
    final details = [
      if (e.room.isNotEmpty) e.room,
      if (e.teacher.isNotEmpty) e.teacher,
      if (agenda?.seat?.isNotEmpty == true) e.seatOf(context),
    ];
    final badge = course == null
        ? context.fmt('%d月%d日', [e.date.month, e.date.day])
        : context.weeks(course.weeks);
    final body = Padding(
      padding: const EdgeInsets.all(14),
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
                child: Text(
                  e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                ),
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
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: time,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      for (final extra in details) TextSpan(text: '｜$extra'),
                    ],
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    color: ink.withValues(alpha: .8),
                  ),
                ),
              ),
              if (own) ...[
                const SizedBox(width: 10),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(44, 28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onPressed: () => onAction(EntryAction.edit),
                  child: Text(context.tr('编辑')),
                ),
              ],
            ],
          ),
          if (e.inactive || e.cancelled)
            Text(
              context.tr(e.cancelled ? '本日停课' : '非本周课程'),
              style: TextStyle(color: ink),
            ),
          if (draft != null)
            _DetailNote(draft)
          else if (e.note.isNotEmpty)
            Text(e.note, style: TextStyle(color: ink)),
          if (!own && course != null)
            NexioTile(e.source, onTap: () => onAction(EntryAction.select)),
          if (showActions && own)
            Wrap(
              children: [
                if (_canCopy(e, style))
                  TextButton(
                    onPressed: () => onAction(EntryAction.copy),
                    child: Text(context.tr('复制课程')),
                  ),
                TextButton(
                  onPressed: () => onAction(EntryAction.delete),
                  child: Text(context.tr('删除')),
                ),
              ],
            ),
        ],
      ),
    );
    final card = paint.wrap(
      style,
      20,
      FadeTransition(
        opacity: reveal,
        child: agenda?.exam == false
            ? AgendaStripe(color: tint, child: body)
            : body,
      ),
    );
    if (!conflict) return card;
    return DecoratedBox(
      key: ValueKey('conflict-${e.id}'),
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(
            color: Color(0xfff44336),
            width: 2,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
      ),
      child: card,
    );
  }
}

class _DetailNote extends StatefulWidget {
  const _DetailNote(this.draft);
  final _Notes draft;

  @override
  State<_DetailNote> createState() => _DetailNoteState();
}

class _DetailNoteState extends State<_DetailNote> {
  late final controller = TextEditingController(text: widget.draft.text);
  final focus = FocusNode();
  bool editing = false;

  @override
  void dispose() {
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  void _switchScope() {
    final draft = widget.draft;
    setState(() {
      draft.only = !draft.only;
      controller.value = TextEditingValue(
        text: draft.text,
        selection: TextSelection.collapsed(offset: draft.text.length),
      );
    });
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final filled = draft.text.trim().isNotEmpty;
    final accent = context.accent;
    final preview = filled && !editing;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: editing || filled
            ? accent.withValues(alpha: .06)
            : context.ink.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: preview
          ? NexioPress(
              onTap: () {
                setState(() => editing = true);
                focus.requestFocus();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Text(
                      context.tr('备注'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        draft.text.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: context.ink),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Row(
              children: [
                Expanded(
                  child: Focus(
                    onFocusChange: (active) => setState(() => editing = active),
                    child: TextField(
                      focusNode: focus,
                      controller: controller,
                      maxLength: 50,
                      maxLines: 4,
                      minLines: 1,
                      textInputAction: TextInputAction.done,
                      onChanged: (text) => draft.text = text,
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: context.ink,
                      ),
                      decoration: InputDecoration(
                        hintText: context.tr(editing ? '临时通知、要带的东西…' : '添加备注'),
                        hintStyle: TextStyle(color: context.actionColor),
                        isDense: true,
                        counterText: '',
                        contentPadding: const EdgeInsets.fromLTRB(
                          12,
                          10,
                          8,
                          10,
                        ),
                      ),
                    ),
                  ),
                ),
                if (editing && draft.week > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: NexioPress(
                      onTap: _switchScope,
                      child: Container(
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Text(
                          draft.only
                              ? context.fmt('仅第%d周', [draft.week])
                              : context.tr('所有周'),
                          style: TextStyle(fontSize: 12, color: accent),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
