import '../domain/plans.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import '../domain/special.dart';
import 'kit.dart';
import 'lesson_time.dart';
import 'operation.dart';
import 'page_morph.dart';
import 'edit_sheet.dart';
import 'quick_times.dart';
import 'routine_dialogs.dart';
import 'routine_overlap.dart';
import 'special_band.dart';
import 'special_time.dart';
import 'weekday_times.dart';

int _required(Schedule s) => s.courses
    .where((c) => c.custom == null)
    .fold<int>(1, (n, c) => n < c.last ? c.last : n);

Future<void> sectionCounts(BuildContext context) async {
  final m = context.read;
  final s = m.schedule;
  final counts = await wheels(context, '课表节数设置', [
    for (int i = 0; i < 3; i++)
      (
        label: periods[i],
        current: s.routine.counts[i],
        min: 0,
        max: 6,
        format: null,
      ),
  ], note: '节次决定课表的行数，所有作息方案共用');
  if (counts == null || !context.mounted) return;
  try {
    s.routine = s.routine.withCounts(counts, minimum: _required(s));
    m.changed();
  } on SectionOverlap catch (e) {
    showSectionConflict(context, e);
  } on FormatException catch (e) {
    context.toast(e.message);
  }
}

String _date(BuildContext context, Json plan) => context.fmt('%d月%d日起', [
  plan.integer('effectiveMonth', 1),
  plan.integer('effectiveDay', 1),
]);

class RoutinesPage extends StatelessWidget {
  const RoutinesPage({super.key, this.embedded = false});
  final bool embedded;
  Future<void> _edit(BuildContext context, int? index, [Rect? anchor]) async {
    final m = context.read;
    final s = m.schedule;
    final current = s.routine;
    final plans = current.plans;
    final Json? result;
    if (index == null) {
      result = await addRoutine(context, current, m.today);
    } else {
      final editor = _PlanEditor(current.edit(plans[index]), index, plans);
      result = await Navigator.of(context).push(
        CardPageRoute<Json>(
          builder: (_) => editor,
          anchor: anchor!,
          animate: !MediaQuery.disableAnimationsOf(context),
        ),
      );
    }
    if (result == null ||
        !context.mounted ||
        s != m.schedule ||
        current != s.routine) {
      return;
    }
    if (index == null) {
      plans.add(result);
    } else if (result.isEmpty) {
      plans.removeAt(index);
    } else {
      plans[index] = result;
    }
    try {
      s.routine = current.withPlans(plans);
      m.changed();
    } on FormatException catch (e) {
      context.toast(e.message);
    }
  }

  Future<void> _copy(BuildContext context) async {
    final m = context.read;
    final s = m.schedule;
    final choices = m.library.schedules.where((v) => v != s).toList();
    if (choices.isEmpty) return;
    final other = await copyRoutine(context, choices, _required(s));
    if (other == null || !context.mounted || s != m.schedule) return;
    s.routine = Routine(other.routine.toJson());
    m.changed();
    context.toast(context.fmt('已复制「%s」的时间配置', [other.name]));
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final r = m.schedule.routine;
    final plans = r.plans;
    final current = r.forDate(m.today);
    return PageShell(
      '上课时间',
      embedded: embedded,
      children: [
        NexioSection(context.tr('作息方案'), top: 8),
        NexioCard(
          children: [
            for (int i = 0; i < plans.length; i++)
              Builder(
                builder: (row) => NexioTile(
                  planName(row, plans[i]),
                  subtitle: plans.length == 1
                      ? context.tr('始终生效')
                      : context.fmt('%s生效', [_date(context, plans[i])]),
                  chevron: true,
                  trailing: plans.length == 1 || samePlanDate(current, plans[i])
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.accent.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            context.tr('生效中'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: context.accent,
                            ),
                          ),
                        )
                      : null,
                  onTap: () => _edit(context, i, entryAnchor(row)),
                ),
              ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            NexioTile(
              context.tr('添加作息'),
              subtitle: context.tr('同一套节次，换一套时间'),
              onTap: () => _edit(context, null),
            ),
          ],
        ),
        NexioSection(context.tr('更多')),
        NexioCard(
          children: [
            NexioTile(
              context.tr('从其他课表复制'),
              subtitle: m.library.schedules.length == 1
                  ? context.tr('没有其他课表可复制')
                  : context.tr('完整复制该课表的节次与全部作息'),
              onTap: () => _copy(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlanEditor extends StatefulWidget {
  const _PlanEditor(this.draft, this.index, this.plans);
  final Routine draft;
  final int index;
  final List<Json> plans;
  @override
  State<_PlanEditor> createState() => _EditorState();
}

class _EditorState extends State<_PlanEditor> {
  Routine get r => widget.draft;
  Json get data => r.data;
  late bool expanded;

  @override
  void initState() {
    super.initState();
    expanded = data.flag('quickTimeEnabled');
    r.freezeTimes();
  }

  bool get seasonal => widget.plans.length > 1;
  late final TextEditingController name = TextEditingController(
    text: data.str('name'),
  );
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) {
      context.toast('请输入作息名称');
      return;
    }
    if (seasonal) {
      for (int i = 0; i < widget.plans.length; i++) {
        final p = widget.plans[i];
        if (i != widget.index && samePlanDate(p, data)) {
          context.toast('该日期已有作息，请换一个生效日期');
          return;
        }
      }
    }
    try {
      r.validate();
      final overlaps = r.specialOverlaps().toList();
      if (overlaps.isNotEmpty &&
          !await confirmSpecialOverlaps(context, overlaps)) {
        return;
      }
      if (!mounted) return;
      data['name'] = limited(name.text, 30);
      Navigator.pop(context, r.toJson()..remove('routines'));
    } on SectionOverlap catch (e) {
      showSectionConflict(context, e);
    } on FormatException catch (e) {
      context.toast(e.message);
    }
  }

  Future<void> editDay() async {
    final date = await pickDate(
      context,
      DateTime(
        2000,
        data.integer('effectiveMonth', 1),
        data.integer('effectiveDay', 1),
      ),
      annual: true,
      help: '每年生效日期',
    );
    if (date != null && mounted) {
      setState(
        () => data.addAll({
          'effectiveMonth': date.month,
          'effectiveDay': date.day,
        }),
      );
    }
  }

  Future<void> edit(Lesson lesson) async {
    final item = await editLessonTime(context, lesson);
    if (item != null && mounted) {
      setState(() => r.setLesson(lesson, item.time, item.name));
    }
  }

  Future<void> block(int? index) async {
    final items = Routine.sortedBlocks(data);
    final current = index == null ? null : items[index];
    final next = await editSpecialBlock(
      context,
      current,
      current?.blockTime ?? r.suggestedBlock,
    );
    if (next == null || !mounted) return;
    if (index == null) {
      items.add(next);
    } else if (next.isEmpty) {
      items.removeAt(index);
    } else {
      items[index] = next;
    }
    setState(() => data['specialBlocks'] = items);
  }

  @override
  Widget build(BuildContext context) {
    List<Lesson> lessons = [];
    String? error;
    try {
      lessons = r.lessons();
    } on FormatException catch (e) {
      error = e.message;
    }
    final blocks = Routine.sortedBlocks(data);
    return PageShell(
      '编辑作息',
      close: true,
      actions: [
        PageAction(
          NexioSymbol.ok,
          '保存',
          context.withHaptic(Haptic.confirm, save),
        ),
      ],
      children: [
        NexioSection(context.tr('作息名称'), top: 14),
        NexioCard(
          color: context.ink.withValues(alpha: context.dark ? .12 : .04),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          children: [
            TextField(
              controller: name,
              maxLength: 30,
              decoration: InputDecoration(
                counterText: '',
                hintText: context.tr('请输入作息名称'),
                border: InputBorder.none,
              ),
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            NexioTile(
              context.tr('生效日期'),
              subtitle: seasonal
                  ? context.fmt('每年 %d月%d日起自动切换', [
                      data.integer('effectiveMonth', 1),
                      data.integer('effectiveDay', 1),
                    ])
                  : context.tr('始终生效'),
              enabled: seasonal,
              onTap: editDay,
            ),
          ],
        ),
        gap,
        QuickTimes(
          r,
          expanded: expanded,
          onToggle: (value) => setState(() => expanded = value),
          onApplied: () => setState(() {}),
        ),
        if (error != null) Note(error),
        for (int i = 0; i < 3; i++)
          if (lessons.any((l) => l.period == i)) ...[
            NexioSection(context.tr(periods[i])),
            NexioCard(
              children: [
                for (final lesson in lessons.where((l) => l.period == i))
                  NexioTile(
                    lesson.name.isEmpty
                        ? context.fmt('第%d节', [lesson.index])
                        : context.fmt('第%d节 %s', [lesson.index, lesson.name]),
                    detail: lesson.span.toString(),
                    onTap: () => edit(lesson),
                  ),
              ],
            ),
          ],
        NexioSection(context.tr('特殊课程')),
        NexioCard(
          children: [
            for (int i = 0; i < blocks.length; i++)
              NexioTile(
                blocks[i].str('name').trim().isEmpty
                    ? context.tr('特殊课程')
                    : blocks[i].str('name'),
                subtitle: specialSummary(context, blocks[i]),
                onTap: () => block(i),
              ),
            NexioTile(
              context.tr(blocks.isEmpty ? '暂无特殊课程' : '添加特殊课程'),
              subtitle: blocks.isEmpty ? context.tr('点击添加早读、眼保健操等无编号时段') : null,
              onTap: () => block(null),
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            NexioTile(
              context.tr('按星期调整'),
              subtitle: r.customDays.isEmpty
                  ? context.tr('不同星期可单独调整上下课时间')
                  : r.customDays.map((d) => context.weekday(d)).join(' '),
              onTap: lessons.isEmpty
                  ? null
                  : () async {
                      final changes = await context.push<Json>(
                        WeekdayTimesPage(r),
                      );
                      if (changes != null && mounted) {
                        setState(() => data['weekdayTimes'] = changes);
                      }
                    },
            ),
          ],
        ),
        if (seasonal) ...[
          gap,
          DeleteButton(
            '删除作息',
            () async {
              if (await confirm(
                    context,
                    '删除作息',
                    context.fmt('确定要删除作息「%s」吗？\n此操作不可撤销。', [name.text]),
                    ok: '删除',
                    destructive: true,
                  ) &&
                  context.mounted) {
                Navigator.pop(context, <String, dynamic>{});
              }
            },
            background: context.ink.withValues(alpha: context.dark ? .1 : .06),
          ),
        ],
      ],
    );
  }
}
