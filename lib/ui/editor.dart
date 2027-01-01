import 'dart:math' as math;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import '../domain/course.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import '../domain/agenda.dart';
import '../domain/course_groups.dart';
import 'course_palette.dart';
import 'entry_forms.dart';
import 'entry_time.dart';
import 'kit.dart';
import 'agenda_repeat_controls.dart';
import 'meeting_weeks.dart';
import 'card_reveal.dart';
import 'agenda_reminder.dart';
import 'edit_sheet.dart';

export 'entry_time.dart' show EntryKind;

Future<bool?> editEntry(
  BuildContext context,
  Slot slot, {
  Course? course,
  Agenda? agenda,
  EntryKind kind = EntryKind.course,
}) => sheet<bool>(
  context,
  EntryEditor(slot: slot, course: course, agenda: agenda, kind: kind),
  full: true,
);

Future<bool?> editMeeting(
  BuildContext context,
  CourseRecord source, {
  bool add = false,
}) {
  final m = context.read;
  final date = source is Course && !add
      ? m.schedule.dateOf(source.weeks.first, source.day)
      : m.today;
  return sheet<bool>(
    context,
    EntryEditor(slot: Slot(date), meeting: (source: source, add: add)),
    full: true,
  );
}

Future<bool> deleteAgenda(BuildContext context, Agenda item) async {
  final model = context.read;
  final accepted = await confirm(
    context,
    item.exam ? '删除考试' : '删除日程',
    context.fmt('删除「%s」？该操作不可撤销。', [item.title]),
    ok: '删除',
    destructive: true,
  );
  if (!accepted || !context.mounted) return false;
  model.deleteAgenda(item.id);
  return true;
}

class EntryEditor extends StatefulWidget {
  const EntryEditor({
    super.key,
    required this.slot,
    this.course,
    this.preview,
    this.meeting,
    this.agenda,
    this.kind = EntryKind.course,
  });
  final Slot slot;
  final Course? course;

  /// When editing an import draft, only the draft can change.
  final Schedule? preview;
  final ({CourseRecord source, bool add})? meeting;
  final Agenda? agenda;
  final EntryKind kind;
  @override
  State<EntryEditor> createState() => _EditorState();
}

class _EditorState extends State<EntryEditor>
    with SingleTickerProviderStateMixin {
  late final reveal = AnimationController(
    vsync: this,
    duration: CardReveal.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      reveal.value = 1;
    } else if (reveal.isDismissed) {
      reveal.forward();
    }
  }

  void changeTab(int i) {
    if (agenda == (i == 1)) return;
    FocusScope.of(context).unfocus();
    form.jumpTo(0);
    setState(() {
      agenda = i == 1;
      error = null;
    });
    if (!MediaQuery.disableAnimationsOf(context)) reveal.forward(from: 0);
  }

  final form = ScrollController();
  late final LessonForm lesson;
  late final AgendaForm plan;
  late bool agenda = widget.agenda != null || widget.kind != EntryKind.course;
  EntryForm get draft => agenda ? plan : lesson;
  EntryKind get kind => agenda ? plan.kind : EntryKind.course;
  bool get existing => widget.agenda != null || lesson.previous is Course;
  bool get canSwitch =>
      !existing && widget.meeting == null && widget.kind != EntryKind.exam;
  String? error;
  bool requesting = false;

  @override
  void initState() {
    super.initState();
    lesson = LessonForm(
      widget.preview ?? context.read.schedule,
      widget.slot,
      widget.meeting?.source ?? widget.course,
      add: widget.meeting?.add ?? false,
    );
    plan = AgendaForm(widget.slot, widget.agenda, widget.kind);
  }

  @override
  void dispose() {
    reveal.dispose();
    form.dispose();
    lesson.dispose();
    plan.dispose();
    super.dispose();
  }

  void fail(String text) {
    setState(() => error = text);
    if (form.hasClients) {
      form.animateTo(
        0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> submit() async {
    if (requesting) return;
    final model = context.read;
    if (draft.name.text.trim().isEmpty) return fail(kind.requiredName);
    final issue = agenda ? plan.validate() : lesson.validate();
    if (issue != null) return fail(issue);
    if (agenda) {
      final event = plan.event();
      if (event.reminder != null && model.persistent) {
        requesting = true;
        try {
          final allowed = await model.device.notifications();
          if (!mounted) return;
          if (!allowed) return fail('未授予通知权限，请允许通知或关闭日程提醒');
        } on Exception {
          if (mounted) fail('无法开启日程提醒');
          return;
        } finally {
          requesting = false;
        }
      }
      model.setAgenda(event);
    } else if (widget.preview case final preview?) {
      preview.courses[preview.courses.indexOf(widget.course!)] = lesson
          .meetings()
          .single;
    } else {
      lesson.schedule.saveMeetings(
        lesson.meetings(),
        previousId: lesson.previous?.id,
      );
      model.changed();
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> sections() async {
    final lessons = lesson.schedule.routine.lessons(
      widget.slot.date,
      lesson.days.firstOrNull,
    );
    if (lessons.isEmpty) return;
    final picked = await sheet<(int, int)>(
      context,
      SectionPicker(
        math.max(lesson.first, 1),
        math.max(lesson.last, 1),
        lessons.length,
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      lesson.first = picked.$1;
      lesson.last = picked.$2;
      lesson.span = Course.sectionRange(lessons, lesson.first, lesson.last)!;
    });
  }

  Widget _time() => NexioTile(
    context.tr(agenda ? '时间' : '上课时间'),
    detail: context.timeSpan(draft.span),
    onTap: () async {
      final time = await sheet<Span>(
        context,
        EntryTimePicker(draft.start, draft.end, kind: kind),
      );
      if (time != null && mounted) setState(() => draft.span = time);
    },
  );

  Widget _card(List<Widget> children, {EdgeInsets padding = EdgeInsets.zero}) =>
      NexioCard(color: context.sheetCard, padding: padding, children: children);

  List<Widget> _course() => [
    _card([
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 5,
        children: [
          Text(context.tr('上课星期'), style: heading),
          NexioCheckbox(
            value: lesson.custom,
            label: context.tr('自定义时间'),
            haptics: context.model.prefs.flag('haptic', true),
            onTap: () => setState(() => lesson.custom = !lesson.custom),
          ),
        ],
      ),
      const SizedBox(height: 10),
      NexioRangeGrid(
        key: const ValueKey('course-days'),
        count: 7,
        columns: 7,
        selection: lesson.days,
        multiple: lesson.multiple,
        haptics: context.model.prefs.flag('haptic', true),
        label: (i) => context.weekday(i, short: true),
        onChanged: (days) => setState(() => lesson.changeDays(days)),
      ),
    ], padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17)),
    _card([
      NexioCardExpand(visible: lesson.custom, builder: (_) => _time()),
      NexioCardExpand(
        visible: !lesson.custom,
        builder: (_) => NexioTile(
          context.tr('上课节次'),
          detail: lesson.first == 0
              ? context.tr('未设置')
              : context.fmt('第%d - %d节', [lesson.first, lesson.last]),
          onTap: sections,
        ),
      ),
    ]),
    MeetingWeeks(
      days: lesson.days,
      selection: lesson.weeks,
      conflicts: lesson.conflicts,
      onChanged: (selected) => setState(() => lesson.weeks = selected),
    ),
  ];

  List<Widget> _agenda() => [
    _card([
      NexioTile(
        context.tr('日期'),
        detail: context.dayLabel(plan.date),
        onTap: () async {
          final value = await pickDate(context, plan.date);
          if (value != null && mounted) setState(() => plan.date = value);
        },
      ),
      _time(),
    ]),
    if (!plan.exam)
      _card([
        AgendaRepeatControls(
          date: plan.date,
          value: plan.repeat,
          onChanged: (value) => setState(() => plan.repeat = value),
        ),
      ]),
    _card([
      AgendaReminder(
        minutes: plan.reminder,
        exam: plan.exam,
        onChanged: (value) => setState(() => plan.reminder = value),
      ),
    ]),
  ];

  Future<void> deleteCourse(Course item) async {
    final model = context.read;
    final accepted = await confirm(
      context,
      '删除课程',
      context.fmt('确定要删除课程「%s」吗？\n此操作不可撤销。', [item.name]),
      ok: '删除',
      destructive: true,
    );
    if (!accepted || !mounted) return;
    lesson.schedule.removeRecords({item.id});
    if (widget.preview == null) model.changed();
    Navigator.pop(context, true);
  }

  Widget _info() {
    Widget field(
      String label,
      TextEditingController controller, {
      int maxLength = 120,
      String hint = '非必填',
    }) => EntryField(
      label,
      controller,
      hint: hint,
      minHeight: 53,
      maxLength: maxLength,
    );
    return _card([
      if (widget.meeting == null)
        field(kind.title, draft.name, hint: '必填', maxLength: agenda ? 50 : 200),
      field(kind.room, draft.room, maxLength: agenda ? 30 : 150),
      if (agenda && plan.exam) field('座位号', plan.seat),
      if (!agenda) field('教师', lesson.teacher),
      field('备注', draft.note, maxLength: 50),
    ], padding: const EdgeInsets.symmetric(vertical: 3));
  }

  List<Widget> _cards() => [
    _info(),
    if (agenda) ..._agenda() else ..._course(),
    if (widget.meeting == null)
      _card([
        Text(context.tr(kind.color), style: heading),
        gap,
        ValueListenableBuilder(
          valueListenable: draft.name,
          builder: (context, _, _) => CoursePalette(
            draft.color,
            onChanged: (value) => setState(() => draft.color = value),
          ),
        ),
      ], padding: const EdgeInsets.all(16)),
    if (agenda && canSwitch)
      _card([
        ToggleTile(
          '考试',
          plan.exam,
          (v) => setState(() {
            plan.exam = v;
            error = null;
          }),
        ),
      ]),
    if (widget.agenda case final item?)
      DeleteButton(plan.exam ? '删除考试' : '删除日程', () async {
        if (await deleteAgenda(context, item) && mounted) {
          Navigator.pop(context, true);
        }
      }),
    if (widget.course case final item?
        when lesson.schedule.courses.contains(item))
      DeleteButton('删除', () => deleteCourse(item)),
  ];

  @override
  Widget build(BuildContext context) {
    final title = existing ? kind.edit : kind.create;
    final safe = MediaQuery.paddingOf(context).bottom;
    // The modal already excludes the top safe area. Keep the same gap on
    // a small phone, a tablet and a resized window with the keyboard up.
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: EditSheet(
        title,
        onSave: submit,
        child: LayoutBuilder(
          builder: (context, space) {
            final pinned = space.maxHeight >= 240;
            final tabs = canSwitch
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: Segments(
                      const ['课程', '日程'],
                      agenda ? 1 : 0,
                      changeTab,
                    ),
                  )
                : null;
            return Column(
              children: [
                if (pinned && tabs != null) tabs,
                Expanded(
                  key: const ValueKey('form-scroll'),
                  child: ListView(
                    controller: form,
                    dragStartBehavior: DragStartBehavior.down,
                    physics: MiuixBounce.fromDown,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.only(
                      bottom: safe + (space.maxWidth >= 600 ? 12 : 65),
                    ),
                    children: [
                      if (!pinned && tabs != null) tabs,
                      if (tabs == null)
                        SizedBox(height: widget.meeting != null ? 6 : 14),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            context.tr(error!),
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                      for (final (i, card) in _cards().indexed)
                        Padding(
                          key: ValueKey((agenda, i)),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            i == 0 ? 0 : 12,
                            16,
                            0,
                          ),
                          child: CardReveal(
                            clock: reveal,
                            index: i,
                            child: card,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
