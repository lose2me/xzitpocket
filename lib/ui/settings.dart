import '../data/appreciations.dart';
import '../data/feedback.dart';
import '../platform/device.dart';
import 'about/about.dart';
import 'about/license.dart';
import 'about/privacy.dart';
import 'about/support.dart';
import 'adaptive.dart';
import 'ai.dart';
import 'ai/import.dart';
import 'backup.dart';
import 'feedback/contact.dart';
import 'feedback/form.dart';
import 'feedback/history.dart';
import 'holidays.dart';
import 'kit.dart';
import 'list_detail.dart';
import 'mcp.dart';
import 'preferences.dart';
import 'reminders.dart';
import 'routines.dart';
import 'schedule_settings.dart';
import 'settings_icon.dart';
import 'settings_search.dart';
import 'settings_topics.dart';
import 'tablet_layout.dart';
import 'transfer.dart';
import 'updates/history.dart';
import 'updates/preferences.dart';
import 'updates/updates.dart';
import 'webdav.dart';
import 'widgets.dart';

export 'about/about.dart' show AboutPage;
export 'preferences.dart' show Preferences;
export 'schedule_settings.dart' show ScheduleSettings;

class Destination {
  const Destination(this.name, this.icon, this.builder, {this.subtitle});
  final String name;
  final SettingsSymbol icon;
  final String? subtitle;
  final Widget Function(bool embedded) builder;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.onExit, this.railInset});

  /// The tablet's third tab shares the rail with the schedule.
  final VoidCallback? onExit;
  final double? railInset;
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  var pane = GlobalKey<NavigatorState>();
  bool nested = false;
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
  double get titleTravel => PageShell.tabletLayout(context)
      ? 0.0
      : MediaQuery.textScalerOf(context).scale(pageTitle.fontSize!) * 1.45;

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
      clearStack();
      selected = 0;
      searching = false;
      detailOpen = false;
      target = null;
    });
  }

  void clearStack() {
    if (!nested) return;
    // Choosing another item on the left replaces the stack in one frame.
    pane = GlobalKey<NavigatorState>();
    nested = false;
  }

  void closeDetail() {
    FocusScope.of(context).unfocus();
    setState(() {
      detailOpen = false;
      target = null;
    });
  }

  // Keep the same Navigator across width changes. A subpage and its draft
  // can move from the right pane to a phone-sized window without a new route.
  Widget detailStack(bool wide, Widget child) => Builder(
    builder: (context) {
      // Read insets below the Settings scaffold, which already made room for
      // the keyboard. Passing the window insets back in would subtract it twice.
      final media = MediaQuery.of(context);
      final hinge = verticalHinge(context);
      final area = Rect.fromLTRB(
        hinge?.right ?? 0,
        0,
        media.size.width,
        media.size.height,
      );
      return MediaQuery(
        data: hinge == null
            ? media
            : media.removeDisplayFeatures(area).copyWith(size: area.size),
        child: NotificationListener<NavigationNotification>(
          onNotification: (_) {
            final pushed = pane.currentState?.canPop() ?? false;
            if (pushed != nested) {
              setState(() {
                nested = pushed;
                if (pushed) detailOpen = true;
              });
            }
            return true;
          },
          // A modal route only owns this pane. Keep its semantics barrier
          // from discarding the category list and search field to the left.
          child: Semantics(
            container: true,
            child: Navigator(
              key: pane,
              pages: [
                MaterialPage<void>(
                  child: PopScope(
                    canPop: wide,
                    onPopInvokedWithResult: (popped, _) {
                      if (!popped && !wide) closeDetail();
                    },
                    child: child,
                  ),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
        ),
      );
    },
  );

  void open(int index, SettingsSymbol symbol, [SettingTopic? item]) {
    context.read.trace(symbol.action);
    focus.unfocus();
    final document = switch (item?.target) {
      SettingsTarget.license => const OpenSourcePage(),
      SettingsTarget.privacy => const PrivacyPage(),
      _ => null,
    };
    if (document != null) {
      context.push(document);
      return;
    }
    setState(() {
      clearStack();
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
    final summary = context.fmt('%s %s / 共%d周', [
      s.start.iso.replaceAll('-', '/'),
      settingsWeek(context, s.weekAt(m.today)),
      s.weeks,
    ]);
    final route = target?.target ?? SettingsTarget.page;
    final focusTitle = target?.focus;
    final groups = [
      [
        Destination(
          '课表管理',
          SettingsSymbol.schedule,
          (e) => switch (route) {
            SettingsTarget.routines => RoutinesPage(embedded: e),
            SettingsTarget.holidays => HolidaysPage(embedded: e),
            _ => ScheduleSettings(embedded: e, onEntered: returnToList),
          },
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
          (e) => WidgetsPage(
            embedded: e,
            showOptions: target?.section.isNotEmpty ?? false,
          ),
        ),
        Destination(
          'AI 功能',
          SettingsSymbol.assistant,
          (e) => switch (route) {
            SettingsTarget.aiImport => AiImportPage(
              embedded: e,
              onImported: closeDetail,
            ),
            SettingsTarget.mcp => McpPage(embedded: e),
            _ => AiPage(embedded: e),
          },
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
          (e) => TransferPage(
            embedded: e,
            exportFirst: route == SettingsTarget.export,
            tools: target?.section == '其他操作',
          ),
        ),
        Destination(
          '备份与同步',
          SettingsSymbol.backup,
          (e) => route == SettingsTarget.webDav
              ? StoredWebDavPage(embedded: e, onFailure: context.toast)
              : BackupPage(embedded: e, onDraftError: context.toast),
        ),
      ],
      [
        if (!Device.ios)
          Destination(
            '更新',
            SettingsSymbol.update,
            (e) => route == SettingsTarget.updatePreferences
                ? UpdatePreferences(m.updates, embedded: e)
                : UpdatesPage(m.updates, embedded: e),
          ),
        Destination(
          '关于应用',
          SettingsSymbol.about,
          (e) => switch (route) {
            SettingsTarget.history => ChangeHistoryPage(embedded: e),
            _ => AboutPage(embedded: e),
          },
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
          (e) => switch (route) {
            SettingsTarget.feedback => FeedbackForm(
              client: FeedbackClient(m.session),
              embedded: e,
            ),
            SettingsTarget.roadmap || SettingsTarget.feedbackHistory => Builder(
              builder: (pane) {
                final client = FeedbackClient(m.session);
                return FeedbackHistory(
                  client: client,
                  embedded: e,
                  roadmap: route == SettingsTarget.roadmap,
                  onWrite: () => pane.push(FeedbackForm(client: client)),
                );
              },
            ),
            _ => ContactPage(embedded: e),
          },
        ),
      ],
    ];
    final all = groups.expand((g) => g).toList();
    final hosted = widget.railInset != null;
    final layout = TabletLayout.of(context);
    final overlay =
        hosted && layout.overlay && layout.mode == TabletMode.expanded;
    final selectionColor = hosted
        ? context.ink.withValues(alpha: .10)
        : context.accent.withValues(alpha: .09);
    return Scaffold(
      body: ListDetail(
        showDetail: detailOpen,
        railInset: widget.railInset,
        onExit: widget.onExit,
        detailKey: const ValueKey('settings-content'),
        onCancel: searching && !detailOpen ? cancelSearch : null,
        onClose: closeDetail,
        onNestedBack: overlay
            ? () => m.put('tabletNav', TabletMode.rail.index)
            : nested
            ? () => pane.currentState!.maybePop()
            : null,
        detail: (wide) => detailStack(
          wide,
          NexioPreferenceFocus(
            key: ValueKey((selected, route)),
            title: focusTitle == null ? null : context.tr(focusTitle),
            request: request,
            child: all[selected].builder(wide),
          ),
        ),
        list: (wide) => PageShell(
          '设置',
          inPanel: wide,
          embedded: hosted,
          collapseExtent: m.comparing ? null : titleTravel,
          backgroundOffset: searching ? listOffset : 0,
          scrollController: scroll,
          pinnedSliver: m.comparing
              ? null
              : SettingsSearchHeader(
                  inPane: hosted,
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
                  : const Duration(milliseconds: 150),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: searching
                  ? SettingsResults(
                      inPane: hosted,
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
                                      ? selectionColor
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
