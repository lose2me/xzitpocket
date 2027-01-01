import 'kit.dart';
import 'list_detail.dart';
import 'settings_icon.dart';
import '../platform/device.dart';
import 'about/about.dart';
import 'about/support.dart';
import '../data/appreciations.dart';
import 'preferences.dart';
import 'ai.dart';
import 'feedback/contact.dart';
import 'transfer.dart';
import 'backup.dart';
import 'reminders.dart';
import 'widgets.dart';
import 'settings_search.dart';
import 'updates/updates.dart';
import 'updates/preferences.dart';
import 'updates/history.dart';
import 'schedule_settings.dart';

export 'about/about.dart' show AboutPage;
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

  // The Android search slot travels 43.5 dp at the default 30 sp title size.
  double get titleTravel =>
      MediaQuery.textScalerOf(context).scale(pageTitle.fontSize!) * 1.45;

  void _focus() {
    if (!focus.hasFocus || searching) return;
    final folded = titleTravel;
    listOffset = scroll.offset;
    if (listOffset >= folded || MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(folded);
    } else {
      scroll.animateTo(
        folded,
        duration: const Duration(milliseconds: 300),
        curve: const Cubic(.18, 0, .18, 1),
      );
    }
    setState(() => searching = true);
  }

  void cancelSearch() {
    focus.unfocus();
    search.clear();
    setState(() => searching = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !searching) {
        final folded = titleTravel;
        final target = listOffset < folded ? folded : listOffset;
        scroll.jumpTo(target.clamp(0.0, scroll.position.maxScrollExtent));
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

  void open(int index, SettingsSymbol symbol, [SettingTopic? item]) {
    context.read.trace(symbol.action);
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
        if (!Device.ios)
          Destination(
            '更新',
            SettingsSymbol.update,
            (e) => target?.section == '更新设置' || target?.title == '更新设置'
                ? UpdatePreferences(m.updates, embedded: e)
                : UpdatesPage(m.updates, embedded: e),
          ),
        Destination(
          '关于应用',
          SettingsSymbol.about,
          (e) => target?.title == '更新日志'
              ? ChangeHistoryPage(embedded: e)
              : AboutPage(embedded: e),
        ),
        Destination(
          '捐赠支持',
          SettingsSymbol.support,
          (e) =>
              SupportPage(client: AppreciationClient(m.session), embedded: e),
        ),
      ],
      [
        Destination(
          '问题反馈',
          SettingsSymbol.feedback,
          (e) => ContactPage(embedded: e),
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
          collapseExtent: m.comparing ? null : titleTravel,
          backgroundOffset: searching ? listOffset : 0,
          scrollController: scroll,
          pinnedSliver: m.comparing
              ? null
              : SettingsSearchHeader(
                  expanded: searching,
                  controller: search,
                  focus: focus,
                  onCancel: cancelSearch,
                  onChanged: (_) {
                    final folded = titleTravel;
                    if (scroll.offset > folded) scroll.jumpTo(folded);
                    setState(() {});
                  },
                ),
          children: [
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: searching
                  ? SettingsResults(
                      query: search.text,
                      androidApi: androidApi,
                      pages: {for (final d in all) d.icon: d.name},
                      onOpen: (page, topic) => open(
                        all.indexWhere((d) => d.icon == page),
                        page,
                        topic,
                      ),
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
                                    onTap: () => open(all.indexOf(d), d.icon),
                                  ),
                                ),
                            ],
                          ),
                          if (!m.comparing && group != groups.last) gap,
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
