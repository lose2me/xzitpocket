import 'kit.dart';

enum NotificationStyle {
  plain('普通通知'),
  live('实况通知'),
  xiaomi('小米超级岛'),
  apple('灵动岛');

  const NotificationStyle(this.title);
  final String title;

  static Map<NotificationStyle, String> choices(Json status) => {
    plain: plain.title,
    if (ReminderAccess.promotion.available(status.integer('androidApi')))
      live: live.title,
    if (status.flag('superIsland')) xiaomi: xiaomi.title,
    if (status.containsKey('activity')) apple: apple.title,
  };

  static NotificationStyle read(Json status, Json settings) {
    if (!settings.flag('activity', true)) return plain;
    if (status.containsKey('activity')) return apple;
    if (status.flag('superIsland') && settings.flag('superIsland')) {
      return xiaomi;
    }
    if (ReminderAccess.promotion.available(status.integer('androidApi'))) {
      return live;
    }
    return plain;
  }

  Json get settings => {
    'activity': this != plain,
    'superIsland': this == xiaomi,
  };
}

/// The same API gates drive both search and the permission checklist.
enum ReminderAccess {
  promotion('实况通知权限', 36),
  precise('精确闹钟权限', 31),
  battery('电池优化', 26),
  dnd('勿扰权限', 29),
  autostart('自启动权限', 26);

  const ReminderAccess(this.title, this.since);
  final String title;
  final int since;

  bool available(int api) => api >= since;

  static Iterable<ReminderAccess> forApi(int api) =>
      values.where((item) => item.available(api));

  String detail(bool allowed) => switch (this) {
    battery => allowed ? '已关闭' : '未关闭',
    autostart => '前往检查',
    _ => allowed ? '已授权' : '未授权',
  };
}

class ReminderChecklist extends StatelessWidget {
  const ReminderChecklist({
    super.key,
    required this.status,
    required this.open,
  });
  final Json status;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xff4caf50);
    const amber = Color(0xffffb347);
    final items = ReminderAccess.forApi(status.integer('androidApi'));
    // Android exposes no cross-vendor autostart status. The user can
    // inspect it in app details, so it never contributes to this count.
    final pending = items
        .where(
          (item) => item != ReminderAccess.autostart && !status.flag(item.name),
        )
        .length;

    return NexioCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              pending == 0
                  ? context.tr('全部已就绪')
                  : context.fmt('%d 项待授权', [pending]),
              style: TextStyle(
                color: pending == 0 ? green : amber,
                fontSize: 17,
              ),
            ),
          ),
        ),
        const Divider(height: 1, indent: 16, endIndent: 16),
        for (final item in items)
          NexioTile(
            context.tr(item.title),
            detail: context.tr(item.detail(status.flag(item.name))),
            detailColor: status.flag(item.name) ? green : null,
            onTap: () => open(item.name),
          ),
      ],
    );
  }
}
