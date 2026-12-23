import 'lesson_time.dart';
import '../domain/plans.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import 'kit.dart';
import 'operation.dart';
import 'weekday_times.dart';
import 'special_band.dart';
import 'quick_times.dart';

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
  } on FormatException catch (e) {
    context.toast(e.message);
  }
}

String _date(BuildContext context, Json plan) => context.fmt('%d月%d日起', [
  plan.integer('effectiveMonth', 1),
  plan.integer('effectiveDay', 1),
]);

class RoutinesPage extends StatelessWidget {
  const RoutinesPage({super.key});
  Future<void> _edit(BuildContext context, int? index) async {
    final m = context.read;
    final s = m.schedule;
    final plans = s.routine.plans;
    final active = s.routine.forDate(m.today);
    final draft = s.routine.edit(index == null ? active : plans[index]);
    if (index == null) {
      var from = m.today;
      while (plans.any(
        (v) =>
            v.integer('effectiveMonth') == from.month &&
            v.integer('effectiveDay') == from.day,
      )) {
        from = from.addDays(1);
        if (from.daysFrom(m.today) > 366) {
          context.toast('没有可用的生效日期');
          return;
        }
      }
      draft.data.addAll({
        'id': DateTime.now().microsecondsSinceEpoch,
        'name': '',
        'effectiveMonth': from.month,
        'effectiveDay': from.day,
      });
    }
    final result = await context.push<Json>(_PlanEditor(draft, index, plans));
    if (result == null || !context.mounted || s != m.schedule) return;
    if (index == null) {
      plans.add(result);
    } else if (result.isEmpty) {
      plans.removeAt(index);
    } else {
      plans[index] = result;
    }
    try {
      s.routine = s.routine.withPlans(plans);
      m.changed();
    } on FormatException catch (e) {
      context.toast(e.message);
    }
  }

  Future<void> _copy(BuildContext context) async {
    final m = context.read;
    final s = m.schedule;
    final choices = {
      for (final item in m.library.schedules.where((v) => v != s))
        item: item.name,
    };
    if (choices.isEmpty) {
      context.toast('没有其他课表可复制');
      return;
    }
    final other = await choose(
      context,
      '从其他课表复制',
      choices,
      literalOptions: true,
    );
    if (other == null || !context.mounted) return;
    if (other.routine.count < _required(s)) {
      context.toast('目标作息节次不足，会隐藏已有课程');
      return;
    }
    if (await confirm(
      context,
      '复制上课时间',
      context.fmt('用「%s」的节数和全部作息方案替换当前配置？', [other.name]),
      ok: '复制',
    )) {
      s.routine = Routine(other.routine.toJson());
      m.changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final r = m.schedule.routine;
    final plans = r.plans;
    final current = r.forDate(m.today);
    return PageShell(
      '上课时间',
      children: [
        NexioSection(context.tr('作息方案'), top: 8),
        NexioCard(
          children: [
            for (int i = 0; i < plans.length; i++)
              NexioTile(
                plans[i].str('name', '默认作息'),
                subtitle: plans.length == 1
                    ? context.tr('始终生效')
                    : _date(context, plans[i]),
                chevron: true,
                trailing:
                    plans.length == 1 ||
                        current.integer('id') == plans[i].integer('id')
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
                onTap: () => _edit(context, i),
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
                  : null,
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
  final int? index;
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

  bool get seasonal => widget.index == null || widget.plans.length > 1;
  late final TextEditingController name = TextEditingController(
    text: data.str('name'),
  );
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void save() {
    if (name.text.trim().isEmpty) {
      context.toast('请输入作息名称');
      return;
    }
    if (seasonal) {
      for (int i = 0; i < widget.plans.length; i++) {
        final p = widget.plans[i];
        if (i != widget.index &&
            p.integer('effectiveMonth', 1) ==
                data.integer('effectiveMonth', 1) &&
            p.integer('effectiveDay', 1) == data.integer('effectiveDay', 1)) {
          context.toast('作息生效日不能重复');
          return;
        }
      }
    }
    try {
      r.validate();
      data['name'] = limited(name.text, 30);
      Navigator.pop(context, r.toJson()..remove('routines'));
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
    final item = await sheet<({Span time, String name})>(
      context,
      LessonSheet(lesson),
    );
    if (item != null && mounted) {
      setState(() => r.setLesson(lesson, item.time, item.name));
    }
  }

  Future<void> block(int? index) async {
    final items = Routine.sortedBlocks(data);
    final next = await context.push<Json>(
      _SpecialEditor(index == null ? null : items[index]),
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
      r.validate();
    } on FormatException catch (e) {
      error = e.message;
    }
    final blocks = Routine.sortedBlocks(data);
    return PageShell(
      widget.index == null ? '添加作息' : '编辑作息',
      close: true,
      actions: [PageAction(NexioSymbol.ok, '保存', save)],
      children: [
        NexioSection(context.tr('作息名称'), top: 14),
        NexioCard(
          color: context.chip,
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
                blocks[i].str('name', '特殊课程'),
                subtitle: "${blocks[i]['startTime']}-${blocks[i]['endTime']}",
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
        if (widget.index != null && seasonal) ...[
          gap,
          NexioButton(
            context.tr('删除作息'),
            color: Colors.red,
            onPressed: () async {
              if (await confirm(
                    context,
                    '删除作息',
                    '移除此方案后，课表将采用其他作息。',
                    ok: '删除',
                    destructive: true,
                  ) &&
                  context.mounted) {
                Navigator.pop(context, <String, dynamic>{});
              }
            },
          ),
        ],
      ],
    );
  }
}

class _SpecialEditor extends StatefulWidget {
  const _SpecialEditor(this.value);
  final Json? value;
  @override
  State<_SpecialEditor> createState() => _BlockState();
}

class _BlockState extends State<_SpecialEditor> {
  late final Json data = {...?widget.value};
  late final name = TextEditingController(text: data.str('name'));
  late int a = parseHm(data.str('startTime')) ?? 420,
      b = parseHm(data.str('endTime')) ?? 450;
  late List<Json> parts = objects(data['items']);
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> editPart(int? index) async {
    final next = await editArrangement(
      context,
      parts,
      index == null ? null : parts[index],
    );
    if (next == null || !mounted) return;
    setState(() => parts = next);
  }

  void save() {
    if (a >= b || name.text.trim().isEmpty) {
      context.toast('请填写名称和有效时间');
      return;
    }
    Navigator.pop(context, {
      ...data,
      'id': data['id'] ?? DateTime.now().microsecondsSinceEpoch,
      'name': name.text.trim(),
      'startTime': hm(a),
      'endTime': hm(b),
      'items': parts,
    });
  }

  @override
  Widget build(BuildContext context) => PageShell(
    '特殊课程',
    close: true,
    actions: [PageAction(NexioSymbol.ok, '保存', save)],
    children: [
      NexioCard(
        children: [
          EntryField('时段名称', name, hint: '例如早读', maxLength: 30),
          for (final start in [true, false])
            NexioTile(
              context.tr(start ? '开始时间' : '结束时间'),
              detail: hm(start ? a : b),
              onTap: () async {
                final v = await pickTime(
                  context,
                  start ? a : b,
                  title: start ? '开始时间' : '结束时间',
                );
                if (v != null && mounted) {
                  setState(() {
                    if (start) {
                      a = v;
                    } else {
                      b = v;
                    }
                  });
                }
              },
            ),
        ],
      ),
      NexioSection(context.tr('时段安排')),
      NexioCard(
        children: [
          for (int i = 0; i < parts.length; i++)
            NexioTile(
              parts[i].str('name'),
              detail: context.fmt('%s至%s', [
                context.weekday(parts[i].integer('startDay', 1).clamp(1, 7)),
                context.weekday(parts[i].integer('endDay', 1).clamp(1, 7)),
              ]),
              onTap: () => editPart(i),
            ),
          NexioTile(context.tr('添加安排'), onTap: () => editPart(null)),
        ],
      ),
      if (parts.isEmpty) const Note('未指定日期时，每天使用相同的时段名称。'),
      if (widget.value != null) ...[
        gap,
        NexioButton(
          context.tr('删除特殊课程'),
          color: Colors.red,
          onPressed: () async {
            if (await confirm(
                  context,
                  '删除特殊课程',
                  '确定要移除这个时段吗？',
                  destructive: true,
                  ok: '删除',
                ) &&
                context.mounted) {
              Navigator.pop(context, <String, dynamic>{});
            }
          },
        ),
      ],
    ],
  );
}
