import '../../data/updates/controller.dart';
import '../../data/updates/release.dart';
import '../kit.dart';

class UpdatePreferences extends StatelessWidget {
  const UpdatePreferences(this.updates, {super.key, this.embedded = false});
  final UpdateController updates;
  final bool embedded;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (c, _) {
      final locked = updates.beta && updates.hasMirror;
      return PageShell(
        '更新设置',
        embedded: embedded,
        children: [
          NexioCard(
            children: [
              OptionTile<bool>('更新通道', updates.beta, const {
                false: '稳定版',
                true: 'Beta',
              }, updates.setBeta),
              OptionTile<ReleaseSource>(
                '下载源',
                updates.source,
                {
                  for (final s in ReleaseSource.values)
                    if (s.api.isNotEmpty) s: s.label,
                },
                locked || !updates.hasMirror ? null : updates.setSource,
                subtitle: locked ? 'Beta 通道已锁定 Gitee' : '选择应用更新的下载仓库',
              ),
            ],
          ),
          gap,
          NexioCard(
            children: [
              ToggleTile(
                '自动检查更新',
                updates.automatic,
                updates.setAutomatic,
                subtitle: '启动时自动检查是否有新版本',
              ),
              ToggleTile(
                '更新提醒',
                updates.reminders,
                updates.setReminders,
                subtitle: '发现新版本时弹出提醒',
              ),
            ],
          ),
        ],
      );
    },
  );
}
