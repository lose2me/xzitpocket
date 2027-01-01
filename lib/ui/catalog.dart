import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'adaptive.dart';
import 'card_overlay.dart';
import 'card_reveal.dart';
import 'operation.dart';
import 'share_card.dart';
import '../domain/schedule.dart';
import 'list_detail.dart';
import 'kit.dart';
import 'semester_preview.dart';

part 'catalog_actions.dart';

typedef _Groups = Map<String, List<Schedule>>;

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, this.activeCard});
  final GlobalKey? activeCard;
  @override
  State<CatalogPage> createState() => _CatalogState();
}

class _CatalogState extends State<CatalogPage>
    with Operation, SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: CardReveal.firstDuration,
    value: 1,
  );
  bool initial = true;
  ({_Groups groups, Set<Schedule> removed})? leaving;

  late final expanded = <String>{
    if (context.read.schedule.folder.isNotEmpty) context.read.schedule.folder,
  };
  final schedules = <Schedule>{};
  final folders = <String>{};
  bool editing = false;
  Schedule? preview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initial && !MediaQuery.disableAnimationsOf(context)) {
      clock.value = 0;
      clock.animateTo(1, curve: CardReveal.firstCurve);
    }
    initial = false;
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  _Groups grouped() {
    final lib = context.read.library;
    final groups = <String, List<Schedule>>{
      for (final name in lib.folders) name: [],
      '': [],
    };
    for (final s in lib.schedules) {
      (groups[s.folder] ?? groups['']!).add(s);
    }
    return groups;
  }

  void exitEdit() => setState(() {
    schedules.clear();
    folders.clear();
    editing = false;
  });
  void toggle<T>(Set<T> selection, T item) => setState(() {
    editing = true;
    if (!selection.remove(item)) selection.add(item);
  });

  Future<String?> nameDialog({required bool folder, String? current}) {
    final library = context.read.library;
    final title = switch ((folder, current == null)) {
      (true, true) => '新建文件夹',
      (true, false) => '重命名文件夹',
      (false, true) => '新建课表',
      (false, false) => '编辑课表',
    };
    return editText(
      context,
      title,
      hint: folder ? '文件夹名称' : '课表名称',
      value: current ?? '',
      validate: (name) {
        if (name == current) return null;
        if (folder) return library.folders.contains(name) ? '已存在同名文件夹' : null;
        return library.schedules.any((s) => s.name == name) ? '已存在同名课表' : null;
      },
    );
  }

  Future<void> create({bool folder = false}) async {
    context.haptic(Haptic.confirm);
    final name = await nameDialog(folder: folder);
    if (name == null || !mounted) return;
    final m = context.read;
    if (folder) {
      m.library.folders.add(name);
      expanded.add(name);
    } else {
      m.library.add(Schedule(name: name, folder: ''));
      preview = null;
    }
    m.changed();
  }

  Future<void> rename() async {
    final s = schedules.firstOrNull;
    final original = s?.name ?? folders.single;
    final target = await nameDialog(folder: s == null, current: original);
    if (target == null || target == original || !mounted) return;
    final m = context.read;
    if (s != null) {
      m.library.rename(s, target);
    } else {
      m.library.renameFolder(original, target);
      if (expanded.remove(original)) expanded.add(target);
      exitEdit();
    }
    m.changed();
  }

  Future<void> move() async {
    final m = context.read;
    final groups = grouped()..remove('');
    final target = await showCardOverlay<String>(
      context,
      (c) => DialogPanel(
        title: c.tr('移动到'),
        summary: c.fmt('已选中 %d 个课表', [schedules.length]),
        children: [
          gap,
          _FolderTarget('', c.tr('移出文件夹，回到根目录')),
          for (final entry in groups.entries) ...[
            const SizedBox(height: 8),
            _FolderTarget(entry.key, c.fmt('%d 个课表', [entry.value.length])),
          ],
        ],
      ),
      nested: true,
    );
    if (target == null || !mounted) return;
    for (final s in schedules) {
      s.folder = target;
    }
    if (target.isNotEmpty) expanded.add(target);
    exitEdit();
    m.changed();
  }

  Future<void> remove() async {
    final m = context.read;
    if (m.library.schedules.every(schedules.contains)) {
      context.toast('至少保留一张课表');
      return;
    }
    final (title, message) = switch ((schedules.isEmpty, folders.isEmpty)) {
      (true, _) => ('解散文件夹', '选中的文件夹将被解散，其中课表移回「全部课表」，课表不会被删除。'),
      (_, true) => ('删除课表', '确定要删除选中的课表吗？'),
      _ => (
        '删除课表与文件夹',
        [
          context.fmt('确定删除选中的 %d 张课表及其中的全部课程吗？', [schedules.length]),
          context.fmt('将解散 %d 个文件夹，未选中的课表移到根目录。', [folders.length]),
        ].join('\n'),
      ),
    };
    if (!await confirm(
          context,
          title,
          message,
          ok: schedules.isEmpty ? '解散' : '删除',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    // Commit once. Only the old row positions survive until the fade ends.
    if (schedules.isNotEmpty && !MediaQuery.disableAnimationsOf(context)) {
      leaving = (groups: grouped(), removed: Set.of(schedules));
    }
    m.library.removeSelection(schedules, folders);
    expanded.removeAll(folders);
    if (schedules.contains(preview)) preview = null;
    exitEdit();
    m.changed();
    if (leaving != null) {
      await clock.animateBack(
        0,
        duration: CardReveal.exitDuration,
        curve: Curves.fastOutSlowIn,
      );
      setState(() {
        leaving = null;
        clock.value = 1;
      });
    }
  }

  void share() => perform(() => shareSchedule(context, schedules.single));

  Future<void> more() async {
    final s = schedules.single;
    final action = await choose(context, s.name, {
      0: '复制课表',
      1: '开启新学期',
    }, literalTitle: true);
    if (action == null || !mounted) return;
    exitEdit();
    final m = context.read;
    preview = null;
    if (action == 0) {
      m.library.add(Schedule.fromJson(jsonDecode(jsonEncode(s.toJson()))));
      if (s.folder.isNotEmpty) expanded.add(s.folder);
      m.changed();
    } else {
      await newSemester(context, s);
    }
  }

  void select(Schedule s) {
    if (context.read.schedule != s) context.read.select(s);
    Navigator.pop(context);
  }

  Widget reveal(Widget card, {Schedule? schedule}) {
    final removed = leaving?.removed.contains(schedule) ?? false;
    return AnimatedBuilder(
      animation: clock,
      child: card,
      builder: (_, child) {
        final t = leaving == null || removed ? clock.value : 1.0;
        return IgnorePointer(
          ignoring: removed || t == 0,
          child: CardReveal.frame(t, child!),
        );
      },
    );
  }

  Widget row(Schedule s, bool wide) {
    void check() => toggle(schedules, s);
    void look() => setState(() => preview = s);
    final m = context.model;
    final card = NexioCard(
      children: [
        ColoredBox(
          color: !editing && wide && (preview ?? m.schedule) == s
              ? context.accent.withValues(alpha: .08)
              : Colors.transparent,
          child: NexioTile(
            s.name,
            subtitle: scheduleSummary(context, s),
            onTap: editing
                ? check
                : wide
                ? look
                : () => select(s),
            onLongPress: context.withHaptic(
              Haptic.longPress,
              editing ? null : check,
            ),
            trailing: editing
                ? NexioCheckMark(value: schedules.contains(s))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (s == m.schedule)
                        NexioIcon(
                          NexioSymbol.check,
                          size: 20,
                          color: context.accent,
                          label: context.tr('当前课表'),
                        ),
                      if (!wide)
                        IconButton(
                          tooltip: context.tr('预览'),
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(40),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: look,
                          icon: NexioIcon(
                            NexioSymbol.show,
                            size: 21,
                            color: context.secondary,
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
    return s == m.schedule
        ? RepaintBoundary(key: widget.activeCard, child: card)
        : reveal(card, schedule: s);
  }

  Widget folder(String name, List<Schedule> items, bool wide) {
    final open = expanded.contains(name);
    void check() => toggle(folders, name);
    void fold() => setState(() {
      if (open) {
        expanded.remove(name);
      } else {
        expanded.add(name);
      }
    });
    return Column(
      key: ValueKey(name),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        reveal(
          NexioCard(
            children: [
              Semantics(
                expanded: editing ? null : open,
                child: NexioTile(
                  name,
                  height: 52,
                  leadingGap: 12,
                  verticalPadding: 14,
                  subtitle: context.fmt('%d 个课表', [items.length]),
                  leading: NexioIcon(
                    editing || open
                        ? NexioSymbol.folderFill
                        : NexioSymbol.folder,
                    color: context.accent,
                    size: 22,
                  ),
                  trailing: editing
                      ? NexioCheckMark(value: folders.contains(name))
                      : AnimatedRotation(
                          turns: open ? .25 : -.25,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 300),
                          curve: Curves.fastOutSlowIn,
                          child: NexioIcon(
                            NexioSymbol.chevronForward,
                            color: context.secondary,
                            size: 16,
                          ),
                        ),
                  onTap: editing
                      ? check
                      : context.withHaptic(Haptic.keyboard, fold),
                  onLongPress: context.withHaptic(
                    Haptic.longPress,
                    editing ? null : check,
                  ),
                ),
              ),
            ],
          ),
        ),
        NexioCardExpand(
          visible: open,
          builder: (context) => Padding(
            padding: const EdgeInsetsDirectional.only(start: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(2, 12, 0, 4),
                    child: Text(
                      context.tr('文件夹内暂无课表'),
                      style: TextStyle(color: context.secondary, fontSize: 14),
                    ),
                  ),
                for (final s in items) ...[gap, row(s, wide)],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget list(bool wide) {
    final canShare = folders.isEmpty && schedules.length == 1;
    final count = folders.length + schedules.length;
    final groups = leaving?.groups ?? grouped();

    return PageShell(
      editing ? '编辑课表' : '全部课表',
      close: editing,
      inPanel: wide,
      contentTop: 6,
      actions: [
        if (!editing) ...[
          PageAction(NexioSymbol.add, '新建课表', () => create()),
          PageAction(
            NexioSymbol.addFolder,
            '新建文件夹',
            () => create(folder: true),
          ),
        ] else if (canShare)
          PageAction(NexioSymbol.more, '更多操作', more),
      ],
      floatingBottom: editing,
      foreground: _CatalogBar(
        visible: editing,
        share: canShare && !busy ? share : null,
        rename: count == 1 ? rename : null,
        move: folders.isEmpty && schedules.isNotEmpty ? move : null,
        remove: count > 0 ? remove : null,
      ),
      children: [
        for (final f in groups.entries)
          if (f.key.isNotEmpty) ...[folder(f.key, f.value, wide), gap],
        for (final s in groups['']!) ...[row(s, wide), gap],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;

    final page = m.library.schedules.contains(preview) ? preview : null;
    final selected = page ?? m.schedule;
    return ListDetail(
      showDetail: page != null,
      onCancel: editing ? exitEdit : null,
      onClose: () => setState(() => preview = null),
      list: list,
      detail: (wide) => SemesterPreview(
        selected,
        key: ObjectKey(selected),
        embedded: wide,
        onSwitch: wide && !editing ? () => select(selected) : null,
      ),
    );
  }
}

String scheduleSummary(BuildContext context, Schedule s) => s.courseCount == 0
    ? context.tr('空课表')
    : context.fmt('共%d周，%d节课', [
        s.courses.expand((c) => c.weeks).toSet().length,
        s.courseCount,
      ]);

Future<void> newSemester(BuildContext context, Schedule s) async {
  final m = context.read;
  final name = await editText(
    context,
    '开启新学期',
    hint: '新课表名称',
    description: '将复用当前课表的所有设置数据，创建一个清空课程的新课表',
    ok: '创建',
    validate: (name) => m.library.schedules.any((item) => item.name == name)
        ? '该课表名称已存在'
        : null,
  );
  if (name == null || !context.mounted) return;
  m.library.add(s.nextSemester(name, m.today));
  m.changed();
  context.toast(context.fmt('「%s」创建成功', [name]));
}
