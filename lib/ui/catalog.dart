import 'dart:convert';
import 'operation.dart';
import 'share_card.dart';
import '../domain/schedule.dart';
import 'list_detail.dart';
import 'kit.dart';
import 'semester_preview.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogState();
}

class _CatalogState extends State<CatalogPage> with Operation {
  final collapsed = <String>{};
  final schedules = <Schedule>{};
  final folders = <String>{};
  bool editing = false;
  Schedule? preview;

  void exitEdit() => setState(() {
    schedules.clear();
    folders.clear();
    editing = false;
  });
  void toggle<T>(Set<T> selection, T item) => setState(() {
    editing = true;
    if (!selection.remove(item)) selection.add(item);
  });

  Future<void> create({bool folder = false}) async {
    final m = context.read;
    final name = await editText(
      context,
      folder ? '新建文件夹' : '新建课表',
      hint: folder ? '文件夹名称' : '课表名称',
    );
    if (name == null || !mounted) return;
    if (folder) {
      if (m.library.folders.contains(name)) {
        context.toast('文件夹已存在');
        return;
      }
      m.library.folders.add(name);
    } else {
      m.library.add(Schedule(name: name, folder: ''));
      preview = null;
    }
    m.changed();
  }

  Future<void> rename() async {
    final m = context.read;
    final s = schedules.firstOrNull;
    final folder = folders.firstOrNull;
    final original = s?.name ?? folder!;
    final target = await editText(
      context,
      s != null ? '编辑课表' : '重命名',
      value: original,
      hint: s != null ? '课表名称' : '文件夹名称',
    );
    if (target == null || !mounted) return;
    if (s != null) {
      m.library.rename(s, target);
    } else {
      if (target != original && m.library.folders.contains(target)) {
        context.toast('文件夹已存在');
        return;
      }
      m.library.renameFolder(original, target);
      if (collapsed.remove(original)) collapsed.add(target);
    }
    exitEdit();
    m.changed();
  }

  Future<void> move() async {
    final m = context.read;
    final options = m.library.folders;
    final target = await choose(
      context,
      '移动到文件夹',
      {'': context.tr('不放入文件夹'), for (final f in options) f: f},
      selected: schedules.map((s) => s.folder).toSet().singleOrNull,
      literalOptions: true,
    );
    if (target == null ||
        !mounted ||
        target.isNotEmpty && !options.contains(target)) {
      return;
    }
    for (final s in schedules) {
      s.folder = target;
    }
    collapsed.remove(target);
    exitEdit();
    m.changed();
  }

  Future<void> remove() async {
    final m = context.read;
    if (m.library.schedules.every(schedules.contains)) {
      context.toast('至少保留一张课表');
      return;
    }
    final message = [
      if (schedules.isNotEmpty)
        context.fmt('确定删除选中的 %d 张课表及其中的全部课程吗？', [schedules.length]),
      if (folders.isNotEmpty)
        context.fmt('将解散 %d 个文件夹，未选中的课表移到根目录。', [folders.length]),
    ].join('\n');
    if (!await confirm(
          context,
          schedules.isEmpty ? '解散文件夹' : '删除课表',
          message,
          ok: schedules.isEmpty ? '解散' : '删除',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    if (m.library.schedules.every(schedules.contains)) {
      context.toast('至少保留一张课表');
      return;
    }
    m.library.removeSelection(schedules, folders);
    collapsed.removeAll(folders);
    if (schedules.contains(preview)) preview = null;
    exitEdit();
    m.changed();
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
      m.changed();
    } else {
      await newSemester(context, s);
    }
  }

  void select(Schedule s) {
    context.read.select(s);
    Navigator.pop(context);
  }

  Widget row(Schedule s, bool wide) {
    void check() => toggle(schedules, s);
    void look() => setState(() => preview = s);
    final m = context.model;
    return NexioCard(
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
            onLongPress: editing ? null : check,
            trailing: editing
                ? NexioCheckMark(value: schedules.contains(s))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (s == m.schedule)
                        Icon(Icons.check_rounded, color: context.accent),
                      if (!wide)
                        IconButton(
                          tooltip: context.tr('预览'),
                          onPressed: look,
                          icon: NexioIcon(
                            NexioSymbol.show,
                            size: 20,
                            color: context.secondary,
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget list(bool wide) {
    final lib = context.model.library;
    final canShare = folders.isEmpty && schedules.length == 1;
    final count = folders.length + schedules.length;
    final groups = <String, List<Schedule>>{for (final f in lib.folders) f: []};
    final root = <Schedule>[];
    for (final s in lib.schedules) {
      (groups[s.folder] ?? root).add(s);
    }

    return PageShell(
      editing ? '编辑课表' : '全部课表',
      close: editing,
      inPanel: wide,
      actions: [
        if (!editing) ...[
          Glyph(Icons.add, '新建课表', () => create()),
          IconButton(
            tooltip: context.tr('新建文件夹'),
            onPressed: () => create(folder: true),
            icon: const NexioIcon(NexioSymbol.addFolder),
          ),
        ] else if (canShare)
          Glyph(Icons.more_vert, '更多操作', more),
      ],
      bottom: !editing
          ? null
          : _CatalogBar(
              share: canShare && !busy ? share : null,
              rename: count == 1 ? rename : null,
              move: folders.isEmpty && schedules.isNotEmpty ? move : null,
              remove: count > 0 ? remove : null,
            ),
      children: [
        for (final f in groups.entries) ...[
          NexioCard(
            children: [
              NexioTile(
                f.key,
                subtitle: context.fmt('%d 个课表', [f.value.length]),
                leading: Icon(
                  editing ? Icons.folder_rounded : Icons.folder_outlined,
                  color: context.accent,
                ),
                trailing: editing
                    ? NexioCheckMark(value: folders.contains(f.key))
                    : Icon(
                        collapsed.contains(f.key)
                            ? Icons.expand_more
                            : Icons.expand_less,
                        color: context.secondary,
                        size: 20,
                      ),
                onTap: editing
                    ? () => toggle(folders, f.key)
                    : () => setState(() {
                        if (!collapsed.remove(f.key)) collapsed.add(f.key);
                      }),
                onLongPress: editing ? null : () => toggle(folders, f.key),
              ),
            ],
          ),
          gap,
          if (!collapsed.contains(f.key))
            for (final s in f.value) ...[row(s, wide), gap],
        ],
        for (final s in root) ...[row(s, wide), gap],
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

class _CatalogBar extends StatelessWidget {
  const _CatalogBar({this.share, this.rename, this.move, this.remove});
  final VoidCallback? share, rename, move, remove;

  @override
  Widget build(BuildContext context) {
    Widget button(NexioSymbol symbol, String title, VoidCallback? action) {
      return Expanded(
        child: Opacity(
          opacity: action == null ? .35 : 1,
          child: NexioPress(
            label: context.tr(title),
            onTap: action,
            child: SizedBox(
              height: 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  NexioIcon(symbol, size: 23),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      context.tr(title),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 270),
        child: SoftGlass(
          radius: 30,
          material: context.glass,
          child: Row(
            children: [
              button(NexioSymbol.share, '分享', share),
              button(NexioSymbol.edit, '编辑', rename),
              button(NexioSymbol.convertFile, '移动', move),
              button(NexioSymbol.delete, '删除', remove),
            ],
          ),
        ),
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
