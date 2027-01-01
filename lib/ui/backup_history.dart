import '../data/backup_folder.dart';
import '../data/backups.dart';
import 'app_context.dart';

enum BackupAction { restore, export, delete }

class BackupStatus extends StatelessWidget {
  const BackupStatus({
    super.key,
    required this.latest,
    required this.local,
    required this.cloud,
    required this.refresh,
  });

  final String? latest;
  final int local, cloud;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final label = latest == null ? null : backupLabel(latest!);
    final date = parseDate(label?.split(' ').first);
    final days = date == null ? null : context.model.today.daysFrom(date);
    final title = switch (days) {
      null => label ?? context.tr('还没有备份'),
      <= 0 => context.tr('今天已备份'),
      1 => context.tr('昨天备份'),
      _ => context.fmt('%d 天前备份', [days]),
    };
    final status = switch (days) {
      null => label == null ? '尚未备份' : '已保护',
      > 7 => '备份较旧',
      > 1 => '建议备份',
      _ => '已保护',
    };
    final color = label == null || (days ?? 0) > 7
        ? Colors.red
        : context.accent;
    return NexioCard(
      children: [
        NexioTile(
          title,
          subtitle: [
            if (label != null) context.fmt('上次备份 %s', [label]),
            context.fmt('本机 %s 份 / 云端 %s 份', [local, cloud]),
          ].join('\n'),
          onTap: refresh,
          chevron: false,
          trailing: Container(
            constraints: const BoxConstraints(maxWidth: 104),
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Text(
              context.tr(status),
              style: TextStyle(color: color, fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

class BackupHistory extends StatefulWidget {
  const BackupHistory(this.records, {super.key, required this.onAction});
  final List<(String, Backups)> records;
  final void Function(String file, Backups store, BackupAction action) onAction;

  @override
  State<BackupHistory> createState() => _BackupHistoryState();
}

class _BackupHistoryState extends State<BackupHistory> {
  static const preview = 5;
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final records = widget.records;
    return NexioCard(
      children: [
        if (records.isEmpty)
          NexioTile(
            context.tr('暂无备份记录'),
            titleColor: context.ink.withValues(alpha: .6),
          ),
        for (final (name, store) in records.take(preview)) row(name, store),
        if (records.length > preview) ...[
          NexioCardExpand(
            visible: expanded,
            builder: (_) => Column(
              children: [
                for (final (name, store) in records.skip(preview))
                  row(name, store),
              ],
            ),
          ),
          NexioTile(
            expanded
                ? context.tr('收起')
                : context.fmt('查看全部 %d 份记录', [records.length]),
            onTap: () => setState(() => expanded = !expanded),
          ),
        ],
      ],
    );
  }

  Widget row(String name, Backups store) {
    final hint = store is FolderBackups ? store.hint(name) : backupHint(name);
    final title = switch (hint) {
      null => backupLabel(name),
      _ when isRollback(name) => context.tr('恢复前备份'),
      _ => hint.schedule ?? context.tr(hint.single ? '单课表备份' : '全部备份'),
    };
    final note = [
      if (hint != null) backupLabel(name),
      if (hint?.count case final count?) context.fmt('%s 张课表', [count]),
      switch (store) {
        WebDavBackups() => context.tr('WebDAV 云端'),
        FolderBackups(isDownloads: false, :final label) => label,
        _ => context.tr('本机'),
      },
    ].join(' ');
    NexioMenuItem action(String text, BackupAction action) => NexioMenuItem(
      context.tr(text),
      () => widget.onAction(name, store, action),
    );
    return NexioActionDropdown(
      key: ValueKey((store, name)),
      title: title,
      subtitle: note,
      haptics: context.read.prefs.flag('haptic', true),
      surfaceBuilder: glassMenuSurface,
      items: [
        action('恢复备份', BackupAction.restore),
        action('另存为文件', BackupAction.export),
        action('删除备份', BackupAction.delete),
      ],
    );
  }
}
