import 'package:flutter/services.dart';
import 'kit.dart';
import 'list_detail.dart';
import 'settings_icon.dart';
import '../platform/device.dart';
import 'onboarding.dart';
import 'preferences.dart';
import 'ai.dart';
import 'transfer.dart';
import 'backup.dart';
import 'reminders.dart';
import 'widgets.dart';
import 'settings_search.dart';
import 'schedule_settings.dart';

export 'schedule_settings.dart' show ScheduleSettings;
export 'preferences.dart' show Preferences;

class Destination {
  const Destination(this.name, this.icon, this.builder, {this.subtitle});
  final String name;
  final SettingsSymbol icon;
  final String? subtitle;
  final Widget Function(bool embedded) builder;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  int selected = 0;
  int androidApi = 0;
  bool detailOpen = false;
  final scroll = ScrollController();
  bool searching = false;
  double listOffset = 0;
  SettingTopic? target;
  int request = 0;
  final search = TextEditingController();
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    focus.addListener(_focus);
    if (Device.android) {
      context.read.device.call<int>('androidApi').then((api) {
        if (mounted) setState(() => androidApi = api!);
      });
    }
  }

  void _focus() {
    if (!focus.hasFocus || searching) return;
    listOffset = scroll.offset;
    scroll.jumpTo(0);
    setState(() => searching = true);
  }

  void cancelSearch() {
    focus.unfocus();
    search.clear();
    setState(() => searching = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !searching) {
        scroll.jumpTo(listOffset.clamp(0.0, scroll.position.maxScrollExtent));
      }
    });
  }

  void returnToList() {
    focus.unfocus();
    search.clear();
    scroll.jumpTo(0);
    setState(() {
      selected = 0;
      searching = false;
      detailOpen = false;
      target = null;
    });
  }

  void open(int index, [SettingTopic? item]) {
    focus.unfocus();
    setState(() {
      selected = index;
      target = item;
      request++;
      detailOpen = true;
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    search.dispose();
    focus.removeListener(_focus);
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final s = m.schedule;
    final week = s.weekAt(m.today);
    final period = week < 1
        ? '未开始'
        : m.span.onBreak(week)
        ? '放假中'
        : null;
    final summary = context
        .fmt(period == null ? '%s 第%d周 / 共%d周' : '%s %s / 共%d周', [
          s.start.iso.replaceAll('-', '/'),
          period == null ? week : context.tr(period),
          s.weeks,
        ]);
    final groups = [
      [
        Destination(
          '课表管理',
          SettingsSymbol.schedule,
          (e) => ScheduleSettings(embedded: e, onEntered: returnToList),
          subtitle: summary,
        ),
      ],
      [
        Destination(
          '课程提醒',
          SettingsSymbol.reminders,
          (e) => RemindersPage(embedded: e),
        ),
        Destination(
          '桌面小部件',
          SettingsSymbol.widgets,
          (e) => WidgetsPage(embedded: e),
        ),
        Destination(
          'AI 功能',
          SettingsSymbol.assistant,
          (e) => AiPage(embedded: e),
        ),
      ],
      [
        Destination(
          '应用个性化',
          SettingsSymbol.personalization,
          (e) => Preferences(embedded: e, androidApi: androidApi),
        ),
        Destination(
          '导入导出',
          SettingsSymbol.transfer,
          (e) =>
              TransferPage(embedded: e, exportFirst: target?.export ?? false),
        ),
        Destination(
          '备份与同步',
          SettingsSymbol.backup,
          (e) => BackupPage(embedded: e),
        ),
      ],
      [
        Destination(
          '关于应用',
          SettingsSymbol.about,
          (e) => AboutPage(embedded: e),
        ),
      ],
    ];
    final all = groups.expand((g) => g).toList();
    return Scaffold(
      body: ListDetail(
        showDetail: detailOpen,
        detailKey: const ValueKey('settings-content'),
        onCancel: searching && !detailOpen ? cancelSearch : null,
        onClose: () {
          FocusScope.of(context).unfocus();
          setState(() => detailOpen = false);
        },
        detail: (wide) => KeyedSubtree(
          key: ValueKey(selected),
          child: NexioPreferenceFocus(
            title: target == null ? null : context.tr(target!.title),
            request: request,
            child: all[selected].builder(wide),
          ),
        ),
        list: (wide) => PageShell(
          '设置',
          inPanel: wide,
          large: !searching,
          scrollController: scroll,
          pinnedSliver: m.comparing
              ? null
              : SettingsSearchHeader(
                  expanded: searching,
                  controller: search,
                  focus: focus,
                  onCancel: cancelSearch,
                  onChanged: (_) {
                    if (scroll.offset > 0) scroll.jumpTo(0);
                    setState(() {});
                  },
                ),
          children: [
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: searching
                  ? SettingsResults(
                      query: search.text,
                      androidApi: androidApi,
                      pages: {for (final d in all) d.icon: d.name},
                      onOpen: (page, topic) =>
                          open(all.indexWhere((d) => d.icon == page), topic),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final group
                            in m.comparing ? groups.take(1) : groups) ...[
                          NexioCard(
                            children: [
                              for (final d in group)
                                ColoredBox(
                                  color: wide && d == all[selected]
                                      ? context.accent.withValues(alpha: .09)
                                      : Colors.transparent,
                                  child: NexioTile(
                                    context.tr(d.name),
                                    subtitle: d.subtitle,
                                    height: d.subtitle == null ? 56 : 52.5,
                                    verticalPadding: 14,
                                    leading: SettingsIcon(d.icon),
                                    onTap: () => open(all.indexOf(d)),
                                  ),
                                ),
                            ],
                          ),
                          if (!m.comparing) gap,
                        ],
                        if (m.comparing)
                          ShiftSettings(
                            onExit: () {
                              m.setComparison(false);
                              returnToList();
                            },
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key, this.embedded = false});

  Future<void> revokeConsent(BuildContext context) async {
    final exit = Device.android;
    if (!await confirm(
          context,
          '撤回隐私政策同意',
          exit
              ? '撤回后将关闭应用，且需要重新同意隐私政策才能继续使用。确定撤回吗？'
              : '撤回后需重新同意隐私政策才能继续使用，课表将保留在本机。确定撤回吗？',
          ok: exit ? '撤回并退出' : '撤回同意',
          destructive: true,
        ) ||
        !context.mounted) {
      return;
    }
    final model = context.read;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await model.revoke();
    if (exit && model.saveError == null) await SystemNavigator.pop();
  }

  final bool embedded;
  @override
  Widget build(BuildContext context) => PageShell(
    '关于应用',
    embedded: embedded,
    children: [
      const SizedBox(height: 32),
      Center(
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(24),
          child: Image.asset('assets/images/about_app_icon.webp', width: 96),
        ),
      ),
      gap,
      Text(
        context.tr('Nexio课程表'),
        style: pageTitle,
        textAlign: TextAlign.center,
      ),
      Text(
        '3.0.0 Flutter',
        textAlign: TextAlign.center,
        style: TextStyle(color: context.secondary),
      ),
      const SizedBox(height: 32),
      NexioCard(
        children: [
          NexioTile(
            context.tr('隐私政策'),
            onTap: () => context.push(const PrivacyPage()),
          ),
          NexioTile(context.tr('撤回同意'), onTap: () => revokeConsent(context)),
          NexioTile(
            context.tr('开源协议'),
            detail: 'AGPL-3.0',
            onTap: () async {
              final license = await rootBundle.loadString('LICENSE');
              if (context.mounted) {
                context.push(
                  PageShell('开源协议', children: [SelectableText(license)]),
                );
              }
            },
          ),
          NexioTile(
            context.tr('第三方开源许可'),
            onTap: () =>
                showLicensePage(context: context, applicationName: 'Nexio课程表'),
          ),
          NexioTile(
            'NexioSchedule',
            subtitle: 'HaoZai000 Kotlin Compose Multiplatform',
            chevron: false,
          ),
        ],
      ),
    ],
  );
}
