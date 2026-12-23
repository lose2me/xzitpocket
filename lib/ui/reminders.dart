import 'package:flutter/services.dart';
import 'reminder_appearance.dart';
import '../domain/reminders.dart';
import '../domain/reminder_sections.dart';
import 'reminder_sections.dart';
import '../platform/device.dart';
import 'kit.dart';
import 'reminder_access.dart';
import 'operation.dart';

class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<RemindersPage> createState() => _RemindersState();
}

class _RemindersState extends State<RemindersPage>
    with WidgetsBindingObserver, Operation {
  Json status = {};
  AppModel get m => context.read;
  Json get settings => m.reminderSettings;
  void put(String key, dynamic value) => m.updateReminders({key: value});
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    if (!m.persistent) return;
    try {
      final result = object(await m.device.call('status'));
      if (mounted) setState(() => status = result);
    } on PlatformException {
      if (mounted) context.toast('未能读取通知权限');
    } on MissingPluginException {
      if (mounted) setState(() => status = {});
    }
  }

  Future<void> permissions(String name) async {
    if (name == 'notifications' && !status.flag(name)) {
      final granted = await m.device.notifications();
      if (!mounted) return;
      if (granted) {
        await check();
        return;
      }
    }
    await m.device.call('permission', name);
  }

  void enable(bool value) => perform(() async {
    if (value && m.persistent && !await m.device.notifications()) {
      if (mounted) context.toast('需要允许通知才能开启提醒');
      return;
    }
    if (mounted) {
      if (value && !settings.containsKey('enabled')) {
        m.put('reminders', {
          'tomorrow': true,
          'live': false,
          ...settings,
          'enabled': true,
        }, sync: true);
      } else {
        put('enabled', value);
      }
      await check();
    }
  });
  void repost() => perform(() async {
    final sent = await m.repostLive();
    if (!mounted) return;
    context.toast(sent == 0 ? '当前没有正在生效的课中提醒' : '已重新发送课中提醒');
  });

  void test() => perform(() async {
    if (!await m.device.notifications()) {
      if (mounted) context.toast('请先授予通知权限');
      return;
    }
    if (!mounted) return;
    await m.device.call('testReminder', {
      'title': context.tr('课程提醒测试'),
      'promote': settings.flag('activity', true),
      'criticalText': ?LiveAppearance(
        settings,
      ).android.criticalText(context.tr('课程提醒测试'), 'A101'),
      'body': context.tr(Device.android ? '课中提醒 5 分钟后自动结束' : '本机通知已开启'),
      'alertChannel': context.tr('课程与日程提醒'),
      'liveChannel': context.tr('课中提醒'),
    });
    if (mounted) context.toast('已发送测试提醒');
  });
  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final config = model.reminderSettings;
    final enabled = config.flag('enabled');
    final island = status.containsKey('activity');
    final api = status.integer('androidApi');
    final supported = island || ReminderAccess.promotion.available(api);
    final target = NexioPreferenceFocus.of(context)?.title;
    final extras =
        enabled ||
        ['显示教师', '连堂课分节倒计时', '下课提醒'].any((name) => context.tr(name) == target);
    final before = config.integer('before', 20),
        period = config.integer('period');
    final summary = config.integer('summary', 1260);
    final sections = ReminderSections(config, model.schedule.routine.count);
    final lead = before == 0
        ? context.tr('上课时')
        : context.fmt('%d分钟', [before]);
    final range = sections.last == 0
        ? context.fmt('第%d节起', [sections.first])
        : context.fmt('第%d-%d节', [sections.first, sections.last]);
    Widget option(
      String key,
      String label,
      String detail,
      VoidCallback change, {
      bool initial = true,
    }) => ToggleTile(
      label,
      enabled && config.flag(key, initial),
      (v) => put(key, v),
      enabled: enabled,
      detail: detail,
      subtitle: key == 'next' && sections.limited ? range : null,
      onTap: change,
    );
    Widget access(String key, String label) => NexioTile(
      context.tr(label),
      detail: status.flag(key) ? context.tr('已授权') : context.tr('未授权'),
      onTap: () => perform(() => permissions(key)),
    );
    return PageShell(
      '课程提醒',
      embedded: widget.embedded,
      floatingBottom: true,
      bottom: NexioButton(
        context.tr(Device.android ? '测试实时活动' : '测试提醒'),
        onPressed: busy ? null : test,
      ),
      children: [
        NexioCard(
          children: [ToggleTile('开启提醒', enabled, enable, enabled: !busy)],
        ),
        NexioSection(context.tr('提醒内容')),
        NexioCard(
          children: [
            option('next', '下节课提醒', lead, () async {
              final result = await sheet<Json>(
                context,
                ReminderSectionSheet(sections: sections, before: before),
              );
              if (result != null && mounted) {
                m.updateReminders(result);
              }
            }),
            option('tomorrow', '次日课程提醒', hm(summary), () async {
              final v = await pickTime(context, summary, title: '次日课程提醒');
              if (v != null && mounted) put('summary', v);
            }, initial: false),
            option(
              'live',
              '课中提醒',
              period == 0
                  ? context.tr('全程')
                  : context.fmt('下课前 %d 分钟', [period]),
              () async {
                final v = await wheel(
                  context,
                  '课中提醒',
                  period,
                  0,
                  180,
                  format: (v) => v == 0
                      ? context.tr('从上课开始')
                      : context.fmt('下课前 %d 分钟', [v]),
                );
                if (v != null && mounted) put('period', v);
              },
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            if (Device.android && enabled && config.flag('live', true))
              NexioTile(
                context.tr('重新发送课中提醒'),
                onTap: busy ? null : repost,
                trailing: NexioIcon(
                  NexioSymbol.refresh,
                  color: context.accent,
                  size: 20,
                ),
                chevron: false,
              ),
            Builder(
              builder: (entry) => NexioTile(
                context.tr('通知外观'),
                detail: context.tr(
                  config.flag('activity', true) && supported
                      ? (island ? '灵动岛' : '实况通知')
                      : '普通通知',
                ),
                onTap: () => showReminderAppearance(
                  context,
                  activity: supported,
                  island: island,
                  anchor: entryAnchor(entry),
                ),
              ),
            ),
          ],
        ),
        if (ReminderAccess.dnd.available(api)) ...[
          NexioSection(context.tr('上课勿扰')),
          NexioCard(
            children: [
              ToggleTile(
                '自动开启勿扰',
                config.flag('dnd'),
                (v) async {
                  if (v && !status.flag('dnd')) {
                    await permissions('dnd');
                    return;
                  }
                  put('dnd', v);
                },
                enabled: enabled || config.flag('dnd'),
                subtitle: status.flag('dnd')
                    ? '仅在上课期间启用独立的勿扰规则'
                    : '需要先授予勿扰权限才能自动开启勿扰',
              ),
              NexioCardExpand(
                visible: config.flag('dnd') && enabled,
                builder: (_) => OptionTile<int>(
                  '勿扰模式',
                  config.integer('focusMode').clamp(0, 2),
                  const {0: '优先通知', 1: '仅闹钟', 2: '完全勿扰'},
                  (next) => put('focusMode', next),
                ),
              ),
            ],
          ),
        ],
        if (api > 0) ...[
          gap,
          ReminderChecklist(
            status: status,
            open: (key) => perform(() => permissions(key)),
          ),
          if (enabled && !status.flag('notifications')) ...[
            gap,
            NexioCard(children: [access('notifications', '通知权限')]),
          ],
        ] else if (status.isNotEmpty) ...[
          NexioSection(context.tr('系统权限')),
          NexioCard(
            children: [
              access('notifications', '通知权限'),
              if (island) access('activity', '实时活动权限'),
            ],
          ),
        ],
        NexioCardExpand(
          visible: extras,
          builder: (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NexioSection(context.tr('下课与课间')),
              NexioCard(
                children: [
                  ToggleTile(
                    '连堂课分节倒计时',
                    config.flag('perSection'),
                    (v) => put('perSection', v),
                    subtitle: '今日页和课中提醒分别显示每节课和课间的剩余时间',
                  ),
                  ToggleTile(
                    '下课提醒',
                    enabled && config.flag('finish'),
                    (v) => put('finish', v),
                    enabled: enabled,
                  ),
                  ToggleTile(
                    '显示教师',
                    config.flag('teacher', true),
                    (v) => put('teacher', v),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (model.systemError != null) Note(model.systemError!),
        if (api == 0)
          Note(
            status.containsKey('agent') && !status.flag('agent')
                ? '当前版本通过应用进程发送通知。进程被系统冻结或回收后，提醒可能延迟或无法送达。'
                : '提醒保存在设备上，打开应用时会补充后续提醒。',
          ),
      ],
    );
  }
}
