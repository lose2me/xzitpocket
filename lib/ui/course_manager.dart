import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import '../domain/course.dart';
import '../domain/course_groups.dart';
import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'course_grid.dart';
import 'course_group_card.dart';
import 'course_group_detail.dart';
import 'course_palette.dart';
import 'editor.dart';
import 'kit.dart';
import 'list_detail.dart';
import 'card_overlay.dart';
import 'exams.dart';
import 'quick_actions.dart';
import 'empty_state.dart';

class CourseManager extends StatefulWidget {
  const CourseManager({super.key}) : _initial = null;
  const CourseManager._(this._initial);
  final _NameOrder? _initial;

  static Future<void> open(BuildContext context) async {
    final model = context.read;
    final schedule = model.schedule;
    final names = schedule.allCourses.map((c) => c.name).toSet().toList();
    final order = await _NameOrder.load(names, model.device.chineseRanks);
    if (context.mounted &&
        ModalRoute.isCurrentOf(context) == true &&
        model.schedule == schedule) {
      context.push(CourseManager._(order));
    }
  }

  @override
  State<CourseManager> createState() => _CourseManagerState();
}

class _NameOrder {
  const _NameOrder(this.names, this.sorted);
  final List<String> names;
  final List<String> sorted;

  static Future<_NameOrder> load(List<String> names, Collate collate) async =>
      _NameOrder(names, await sortCourseNames(names, collate));
}

class _CourseManagerState extends State<CourseManager> {
  String? selected;
  ({Size size, Rect? rect})? origin;
  String? query;
  final focus = FocusNode();
  late Map<String, CourseGroup> byName;
  late _NameOrder _order = widget._initial ?? const _NameOrder([], []);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = context.model;
    byName = model.schedule.groupedCourses();
    // Changing a time, classroom or color does not change the name order.
    final names = byName.keys.toList();
    if (listEquals(names, _order.names)) return;
    // Start insertions and removals this frame. Keep existing groups in
    // place until the host has ranked the new names.
    final visible = {..._order.sorted.where(byName.containsKey), ...names};
    _order = _NameOrder(names, visible.toList());
    _NameOrder.load(names, model.device.chineseRanks).then((order) {
      if (mounted && _order.names == names) setState(() => _order = order);
    });
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  void search() {
    setState(() {
      query = query == null ? '' : null;
      selected = null;
    });
    if (query != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focus.requestFocus();
      });
    }
  }

  Future<void> change([CourseGroup? group]) async {
    final m = context.read;
    final s = m.schedule;
    final result = await showCardOverlay<({String name, int color})>(
      context,
      (c) => _GroupDialog(s, group),
    );
    if (!mounted || s != m.schedule || result == null) return;
    if (group != null && !s.containsCourse(group.name)) return;
    s.saveGroup(original: group?.name, name: result.name, color: result.color);
    if (group != null && selected == group.name) selected = result.name;
    if (query != null) search();
    m.changed();
  }

  Future<void> remove(CourseGroup group, [CourseRecord? entry]) async {
    final m = context.read;
    final s = m.schedule;
    final records = entry == null ? group.records : [entry];
    final message = records.length == 1 && records.first is CourseDraft
        ? context.fmt('确定删除「%s」吗？', [group.name])
        : records.length == 1
        ? context.fmt('确定删除「%s」的全部周次吗？', [group.name])
        : context.fmt('确定删除「%s」的全部 %d 个上课时段吗？', [group.name, records.length]);
    if (!await confirm(context, '删除课程', message, destructive: true, ok: '删除') ||
        !mounted ||
        m.schedule != s) {
      return;
    }
    s.removeRecords(records.map((r) => r.id).toSet());
    if (selected == group.name && !s.containsCourse(selected!)) selected = null;
    m.changed();
  }

  Future<void> menu(BuildContext card, CourseGroup group) async {
    final m = context.read;
    final s = m.schedule;
    if (m.prefs.flag('haptic', true)) HapticFeedback.selectionClick();
    final action = await quickActions(
      context,
      anchor: entryAnchor(card),
      preview: CourseGroupCard(group),
    );
    if (!mounted || s != m.schedule) return;
    if (action == EntryAction.edit) await change(group);
    if (action == EntryAction.delete) await remove(group);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final groups = [for (final name in _order.sorted) byName[name]!];
    final all = groups.where((g) => g.matches(query ?? '')).toList();
    final page = byName[selected];
    final detail = page ?? all.firstOrNull;
    return ListDetail(
      showDetail: page != null,
      detailOrigin: origin?.size == MediaQuery.sizeOf(context)
          ? origin?.rect
          : null,
      onClose: () => setState(() => selected = null),
      onCancel: query != null && page == null ? search : null,
      list: (wide) => PageShell(
        '课程管理',
        inPanel: wide,
        actions: [
          if (query == null)
            PageAction(
              NexioSymbol.notes,
              '考试安排',
              () => context.push(const ExamSchedule()),
            ),
          if (groups.isNotEmpty || m.library.agenda.isNotEmpty || query != null)
            PageAction(
              query == null ? NexioSymbol.search : NexioSymbol.close,
              query == null ? '搜索课程' : '关闭',
              search,
              size: 23,
            ),
        ],
        contentSliver: SliverMainAxisGroup(
          slivers: [
            if (query != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: NexioSearch(
                    hint: context.tr('搜索课程'),
                    focusNode: focus,
                    onChanged: (v) => setState(() {
                      query = v.toLowerCase().trim();
                      selected = null;
                    }),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 4)),
            if (all.isEmpty && query == null)
              SliverToBoxAdapter(
                child: PageEmptyState.courses(
                  action: NexioButton(
                    context.tr('新建课程'),
                    flat: true,
                    onPressed: change,
                  ),
                ),
              )
            else
              CourseGrid(
                groups: all,
                query: query,
                selection: wide ? detail?.name : null,
                onCreate: change,
                onLongPress: menu,
                onTap: (card, item) {
                  origin = wide
                      ? null
                      : (
                          size: MediaQuery.sizeOf(context),
                          rect: entryAnchor(card),
                        );
                  focus.unfocus();
                  setState(() => selected = item.name);
                },
              ),
            if (query != null) ..._agenda(context, m, all.isEmpty),
          ],
        ),
        children: const [],
      ),
      detail: (wide) => detail == null
          ? const Scaffold(
              body: Center(
                child: SingleChildScrollView(child: PageEmptyState.courses()),
              ),
            )
          : CourseGroupDetail(
              detail,
              key: ValueKey(detail.name),
              wide: wide,
              onRemove: (e) => remove(detail, e),
            ),
    );
  }

  List<Widget> _agenda(BuildContext context, AppModel m, bool noCourses) {
    final items =
        m.library.agenda
            .where((a) => '${a.title} ${a.room}'.toLowerCase().contains(query!))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (items.isEmpty) {
      return [
        if (noCourses)
          const SliverToBoxAdapter(child: PageEmptyState.courses()),
      ];
    }
    return [
      SliverToBoxAdapter(child: NexioSection(context.tr('日程'))),
      SliverList.separated(
        itemCount: items.length,
        separatorBuilder: (c, i) => smallGap,
        itemBuilder: (c, i) {
          final a = items[i];
          return NexioCard(
            children: [
              NexioTile(
                a.title,
                subtitle: '${a.date.iso} ${c.timeSpan(a.span)}',
                onTap: () => editEntry(c, Slot(a.date), agenda: a),
                trailing: PageAction(
                  NexioSymbol.delete,
                  '删除',
                  () => deleteAgenda(c, a),
                ),
              ),
            ],
          );
        },
      ),
    ];
  }
}

class _GroupDialog extends StatefulWidget {
  const _GroupDialog(this.schedule, this.group);
  final Schedule schedule;
  final CourseGroup? group;
  @override
  State<_GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState extends State<_GroupDialog> {
  late String name = widget.group?.name ?? '';
  late int? pickedColor = widget.group?.first.color;
  int get color => pickedColor ?? courseColor(name);
  @override
  Widget build(BuildContext context) {
    final duplicate =
        name != widget.group?.name && widget.schedule.containsCourse(name);
    void submit() {
      if (name.isNotEmpty && !duplicate) {
        Navigator.pop(context, (name: name, color: color));
      }
    }

    return GlassDialog(
      alignment: const Alignment(0, -.10),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: SheetTitle(widget.group == null ? '新建课程' : '编辑课程')),
            NexioTextField(
              inDialog: true,
              label: context.tr('课程名称'),
              autofocus: true,
              maxLength: 200,
              initialValue: widget.group?.name ?? '',
              onChanged: (v) => setState(() => name = v.trim()),
              onSubmitted: (_) => submit(),
              errorText: duplicate ? context.tr('已存在同名课程') : null,
            ),
            const SizedBox(height: 18),
            Text(context.tr('课程颜色'), style: heading),
            smallGap,
            CoursePalette(
              color,
              compact: true,
              onChanged: (v) => setState(() => pickedColor = v),
            ),
            SheetActions(duplicate || name.isEmpty ? null : submit, top: 18),
          ],
        ),
      ),
    );
  }
}
