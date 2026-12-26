import '../domain/reminders.dart';
import 'kit.dart';

class ReminderFocus extends StatelessWidget {
  const ReminderFocus({
    super.key,
    required this.granted,
    required this.request,
  });
  final bool granted;
  final VoidCallback request;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final config = model.reminderSettings;
    final enabled = config.flag('enabled');
    final active = enabled && config.flag('dnd');
    final mode = ClassFocusMode.read(config);
    return NexioCard(
      children: [
        ToggleTile(
          '自动开启勿扰',
          active,
          (value) {
            model.updateReminders({'dnd': value, 'focusMode': mode.index});
            if (value && !granted) request();
          },
          enabled: enabled,
          subtitle: granted ? '上课时自动勿扰，下课后恢复' : '需要先授予勿扰权限才能自动开启勿扰',
        ),
        NexioCardExpand(
          visible: active,
          builder: (c) => Column(
            children: [
              OptionTile<ClassFocusMode>(
                '勿扰模式档位',
                mode,
                {
                  ClassFocusMode.total: '完全勿扰 (DND)',
                  ClassFocusMode.silent: '静音模式 (SILENT)',
                  ClassFocusMode.priority: '勿扰模式 (PRIORITY)',
                  if (mode == ClassFocusMode.alarms)
                    ClassFocusMode.alarms: '仅闹钟',
                },
                (next) {
                  model.updateReminders({'focusMode': next.index});
                  if (!granted) {
                    context.toast('该档位需要勿扰权限，已为你打开授权页');
                    request();
                  }
                },
                summaries: const {
                  ClassFocusMode.total: '屏蔽全部通知与铃声',
                  ClassFocusMode.silent: '关闭铃声与振动',
                  ClassFocusMode.priority: '只放行优先通知',
                },
              ),
              if (!granted) ReminderHint('未授予勿扰权限', onGrant: request),
            ],
          ),
        ),
      ],
    );
  }
}

class ReminderHint extends StatelessWidget {
  const ReminderHint(this.message, {super.key, this.onGrant});
  final String message;
  final VoidCallback? onGrant;
  @override
  Widget build(BuildContext context) {
    final warning = context.dark
        ? const Color(0xffffb347)
        : const Color(0xffb85800);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.tr(message),
              style: TextStyle(color: warning, fontSize: 14),
            ),
          ),
          if (onGrant != null)
            NexioPress(
              onTap: onGrant,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Text(
                  context.tr('去授权'),
                  style: TextStyle(
                    color: context.accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
