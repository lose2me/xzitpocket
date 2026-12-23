import 'dart:io';
import 'kit.dart';
import 'operation.dart';

class AgendaCalendarTile extends StatelessWidget {
  const AgendaCalendarTile({super.key});

  Future<void> configure(
    BuildContext context,
    bool value, {
    bool retry = false,
  }) async {
    final link = context.read.agendaSync;
    if (link.configuring) return;
    bool cleanup = true;
    if (value) {
      if (!retry) {
        final explanation = [
          context.tr(
            '开启后，现有、新增和恢复的全部日程与考试都会写入系统日历，包括名称、时间、地点、备注和座位号。系统可能根据账号设置同步这些内容。',
          ),
          context.tr('修改或删除日程时会同步更新。提醒由本应用发送。'),
          if (Platform.operatingSystem == 'ohos')
            context.tr('未设截止日期的月末规则会按实际日期写入，打开应用时按年补充。'),
        ].join('\n\n');
        if (!await confirm(context, '同步日程与考试', explanation, ok: '开启同步')) return;
      }
    } else {
      final action = await choose(context, '停止同步', {
        1: '移除本应用写入的日程与考试',
        0: '保留已写入的日程与考试',
      });
      if (action == null) return;
      cleanup = action == 1;
    }
    if (!context.mounted) return;
    try {
      await link.configure(value, cleanup: cleanup);
      if (context.mounted && link.error != null) context.toast(link.error!);
    } on Exception catch (e) {
      if (context.mounted) context.toast(messageFor(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = context.model.agendaSync;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ToggleTile(
          '同步日程与考试',
          link.enabled,
          (v) => configure(context, v),
          subtitle: '自动更新系统日历中的全部日程与考试',
          enabled: !link.configuring,
        ),
        if (link.error != null)
          NexioTile(
            context.tr('重试'),
            subtitle: context.tr(link.error!),
            enabled: !link.configuring,
            onTap: () => configure(context, link.enabled, retry: true),
          ),
      ],
    );
  }
}
