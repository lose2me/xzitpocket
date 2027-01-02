import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/grid.dart';
import '../domain/day.dart';
import '../domain/schedule.dart';
import '../domain/schedule_target.dart';
import 'kit.dart';
import 'app_theme.dart';
import 'adaptive.dart';
import 'home_scene.dart';
import 'tablet_layout.dart';
import 'appearance.dart';
import 'actions.dart';
import 'card_origins.dart';
import 'editor.dart';
import 'today.dart';
import 'day_pager.dart';
import 'week_pager.dart';
import 'week_labels.dart';
import 'week_grid_layout.dart';
import 'drag_preview.dart';
import 'settings.dart';
import 'reminders.dart';
import 'settings_route.dart';
import 'catalog_route.dart';
import 'schedule_menu.dart';
import 'chrome.dart';
import 'weather.dart';
import 'minute_timer.dart';
import 'updates/reminder.dart';
import 'notice_prompt.dart';
import 'schedule_import.dart';
import '../platform/device.dart';

class Home extends StatefulWidget {
  const Home({super.key}) : preview = null;
  const Home.preview({
    super.key,
    required int week,
    required int tab,
    required Json style,
  }) : preview = (week: week, tab: tab, style: style);

  /// Renders the same layout without subscribing to platform events, timers,
  /// automatic weather requests or the navigation stack.
  final ({int week, int tab, Json style})? preview;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  late DateTime now, date, preferred;
  late int tab, week;
  late Schedule schedule;
  final gear = NexioMorphBackdrop();
  // Reparent the same viewport when a rotation switches to split view.
  final weekKey = GlobalKey(debugLabel: 'week view');
  final dragging = ValueNotifier<WeekDrag?>(null);
  final dayPosition = DayPosition();
  final todayKey = GlobalKey(debugLabel: 'day view');
  late DateTime semesterStart;
  late int baseWeek;
  late final clock = MinuteTimer(() => context.read.clock(), tick);
  late final device = context.read.device;
  bool deviceActive = false;
  final _updateReminder = UpdateReminder();
  final _notice = NoticePrompt();
  final _incoming = IncomingSchedulePrompt();
  bool _ready = false;
  void checkPrompts() {
    if (!_ready || _incoming.busy || !canShowHomePrompt(context)) return;
    if (_incoming.pending) {
      _notice.pause();
      _updateReminder.pause();
      _incoming.present(context).then((_) {
        if (mounted) checkPrompts();
      });
      return;
    }
    final model = context.read;
    final notice = _notice.resume(context, model.session);
    if (Device.android || Device.harmony) {
      _updateReminder.resume(context, model.updates, after: notice);
    }
  }

  final menus = [MenuController(), MenuController()];
  @override
  void initState() {
    super.initState();
    final model = context.read;
    now = model.clock();
    date = preferred = widget.preview == null
        ? model.preferredDay(now)
        : now.date;
    tab = widget.preview?.tab ?? model.startTab;
    week = widget.preview?.week ?? model.currentWeek;
    semesterStart = model.schedule.start;
    baseWeek = week;
    schedule = model.schedule;
    if (widget.preview != null) return;
    clock.start();
    WidgetsBinding.instance.addObserver(this);
    if (model.persistent) {
      deviceActive = true;
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
        if (!mounted) return;
        unawaited(model.startServices());
        model.saved.then((_) {
          if (!mounted) return;
          _ready = true;
          final state = WidgetsBinding.instance.lifecycleState;
          if (state == null || state == AppLifecycleState.resumed) {
            model.resumeCalDav();
          }
          checkPrompts();
        });
      });
      void openPage(Object? page) {
        if (mounted && page == 'classFocus') {
          context.push(const RemindersPage());
          return;
        }
        if (mounted && page == 'scheduleDocument') {
          _incoming.request();
          if (_ready && !routeVisible) {
            context.toast('收到课表文件，返回首页后可确认导入');
          }
          checkPrompts();
          return;
        }
        final target = ScheduleTarget.parse(page, model.today);
        if (!mounted || target == null) return;
        Navigator.of(context).popUntil((r) => r.isFirst);
        if (!target.week) dayPosition.hour = null;
        changeTab(target.week ? 1 : 0, day: target.date);
        if (target.week || splitView || model.comparing) {
          jump(
            page == 'week'
                ? model.currentWeek
                : model.schedule.weekAt(target.date),
          );
        }
      }

      device.onEvent((call) async {
        if (call.method == 'openPage') openPage(call.arguments);
        if (call.method == 'refreshSchedule') model.refreshSystem();
      });
      device
          .call<String>('initialPage')
          .then(openPage)
          .catchError((Object _) {});
    }
    if (model.recovered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.toast('已从上一次保存的记录中恢复课表');
      });
    }
  }

  bool splitView = false, routeVisible = false;
  bool sidebarOpen = false;
  bool tabletSettings = false;

  @override
  void didUpdateWidget(Home oldWidget) {
    super.didUpdateWidget(oldWidget);
    final spec = widget.preview;
    if (spec != null) {
      tab = context.read.comparing ? 1 : spec.tab;
      now = context.read.clock();
    }
  }

  bool followDay(DateTime time) {
    final next = context.read.preferredDay(time);
    final follows =
        date == preferred || (now.date != time.date && date == now.date);
    preferred = next;
    if (!follows || date == next) return false;
    date = next;
    return true;
  }

  void refreshVisibleWeather() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (widget.preview == null &&
        routeVisible &&
        !tabletSettings &&
        (state == null || state == AppLifecycleState.resumed) &&
        (tab == 0 || splitView) &&
        date == context.read.today) {
      unawaited(context.read.weather.onToday());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final m = context.model;
    if (m.comparing) tab = 1;
    final layout = TabletLayout.of(context);
    sidebarOpen =
        layout.tablet && layout.overlay && layout.mode == TabletMode.expanded;
    final firstVisible = !splitView && layout.split;
    splitView = layout.split;
    if (widget.preview != null) return;
    final returning = !routeVisible;
    routeVisible = ModalRoute.isCurrentOf(context) != false;
    if (followDay(now) || firstVisible || returning) refreshVisibleWeather();
    if (returning &&
        routeVisible &&
        _ready &&
        (_notice.pending || _incoming.pending)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) checkPrompts();
      });
    }
    if (schedule != m.schedule ||
        semesterStart != m.schedule.start ||
        baseWeek != m.currentWeek ||
        week > m.schedule.weeks) {
      semesterStart = m.schedule.start;
      baseWeek = m.currentWeek;
      schedule = m.schedule;
      week = m.currentWeek;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read.trace(LogAction.resume);
      if (_ready) context.read.resumeCalDav();
      checkPrompts();
      tick();
      clock.start();
      unawaited(context.read.refreshAccent());
      context.read.refreshSystem();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      context.read.trace(LogAction.pause);
      _notice.pause();
      _updateReminder.pause();
      clock.stop();
    }
  }

  void tick() {
    final t = context.read.clock();
    final changedDay = followDay(t);
    // The home clock already ticks at the minute boundary. WeatherFeed
    // applies its own opt-in, cache age and failed-request cooldown.
    refreshVisibleWeather();
    if (t.date != now.date) {
      jump(context.read.currentWeek);
      context.read.refreshSystem();
    }
    if (changedDay ||
        t.minute != now.minute ||
        t.hour != now.hour ||
        t.date != now.date) {
      setState(() => now = t);
    }
  }

  @override
  void dispose() {
    _notice.pause();
    _updateReminder.pause();
    gear.dispose();
    dragging.dispose();
    WidgetsBinding.instance.removeObserver(this);
    clock.stop();
    if (deviceActive) device.onEvent(null);
    super.dispose();
  }

  void changeTab(int i, {DateTime? day}) {
    if (menus[tab].isOpen) menus[tab].close();
    if (context.read.comparing) i = 1;
    context.read.trace(i == 0 ? LogAction.today : LogAction.week);

    if (!tabletSettings && tab == i && i == 1 && day == null) {
      jump(context.read.currentWeek);
    }
    setState(() {
      if (day != null) {
        date = day;
      } else if (!tabletSettings && tab == i && i == 0) {
        date = now.date;
      }
      tabletSettings = false;
      tab = i;
    });
    if (i == 0) refreshVisibleWeather();
  }

  void jump(int value) {
    final destination = value.clamp(1, context.read.schedule.weeks);
    if (week == destination) return;
    context.read.trace(LogAction.changeWeek);
    setState(() => week = destination);
  }

  Future<void> pick(int page) async {
    if (page == 0) {
      final next = await pickDate(context, date, help: context.tr('跳转日期'));
      if (next != null && mounted) selectDate(next);
    } else {
      final next = await wheel(
        context,
        '跳转周数',
        week,
        1,
        schedule.weeks,
        format: (i) => weekName(i),
      );
      if (next != null && mounted) jump(next);
    }
  }

  String weekName(int i) => context.week(i);

  Future<void> settings() async {
    if (tabletSettings || ModalRoute.isCurrentOf(context) == false) return;
    context.read.trace(LogAction.settings);
    if (TabletLayout.of(context).tablet) {
      setState(() => tabletSettings = true);
      return;
    }
    final before = schedule.start;
    final source = entryAnchor(gear.origin);
    if (source == null) {
      await context.push(const SettingsPage());
    } else {
      final navigator = Navigator.of(context);
      final route = SettingsRoute(
        source: gear,
        initial: source,
        animate: !MediaQuery.disableAnimationsOf(context),
        builder: (_) => const SettingsPage(),
      );
      final result = navigator.push(route);
      if (route.animate) {
        gear.follow(
          route.animation!,
          gesture: navigator.userGestureInProgressNotifier,
        );
      }
      await result;
    }
    if (mounted && (schedule.start != before || week > schedule.weeks)) {
      jump(context.read.currentWeek);
    }
  }

  Widget topbar(
    BuildContext context,
    int page,
    TabletLayout layout,
    double width,
    Json style,
  ) {
    final wide = layout.tablet;
    final isWeek = page == 1;
    final chrome = ScheduleChrome(
      context,
      isWeek || style.str('wallpaper').isNotEmpty ? style : const {},
    );
    Widget glyph(NexioSymbol symbol, String label, VoidCallback tap) =>
        SizedBox(
          width: ScheduleGlyph.slot,
          child: Center(
            child: NexioPress(
              label: context.tr(label),
              onTap: tap,
              child: ScheduleGlyph(symbol, chrome: chrome),
            ),
          ),
        );
    final title = !isWeek
        ? context.dayLabel(date)
        : context.read.span.onBreak(week)
        ? context.tr('放假中')
        : schedule.weekAt(now.date) < 1
        ? context.tr('学期未开始')
        : weekName(week);
    final center = isWeek && !wide && width >= 320;
    final tools = wide && width >= 296 && !layout.comparing;
    // Management lives in the expanded rail. Keep the overflow menu where
    // a short window, hinge or narrow pane makes those controls unreachable.
    final toolbar = tools && layout.canExpand && width >= (isWeek ? 340 : 390);
    final appearance = tools && (toolbar || width >= 520);
    final mode = isWeek ? 'timeline' : 'dayTimeline';
    final isTimeline = style.flag(mode);
    final header = ScheduleHeader(
      title: title,
      chrome: chrome,
      isWeek: isWeek,
      compact: layout.compact,
      center: center,
      tablet: wide && width >= 390,
      onTap: () => pick(page),
      leading: center && context.model.prefs.flag('weather', true)
          ? WeatherBadge(now: now, compact: true, color: chrome.ink)
          : null,
      actions: [
        if (isWeek && !layout.comparing && !toolbar)
          glyph(
            NexioSymbol.convertFile,
            '切换课表',
            () => CatalogRoute.open(context),
          ),
        if (!isWeek && !style.flag('dayTimeline'))
          glyph(
            NexioSymbol.add,
            '添加',
            () => editEntry(
              context,
              Slot(date, span: DayPlan.newAgendaSpan(date, now, schedule)),
            ),
          ),
        if (appearance)
          glyph(
            NexioSymbol.background,
            '课表外观',
            () => AppearancePage.open(context, week, tab: page),
          ),
        if (tools)
          glyph(
            NexioSymbol.gridView,
            isTimeline ? (isWeek ? '周视图' : '日视图') : '时间轴视图',
            () => ScheduleMenu.selectView(context.read, isWeek, !isTimeline),
          ),
        if (!toolbar && (!layout.split || tab == page))
          ScheduleMenu(
            controller: menus[page],
            preview: widget.preview?.style,
            isWeek: isWeek,
            week: week,
            openSettings: settings,
          ),
      ],
    );
    if (!isWeek || context.model.comparing) return header;
    final gridWide = WeekGridLayout.isWide(width);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        SizedBox(
          key: const ValueKey('weekday-row'),
          height: WeekScrollView.weekdayHeight(gridWide),
          child: WeekdayRow(
            dates: schedule.visibleDates(week, context.model.library.agenda),
            wide: gridWide,
            today: now.date,
            chrome: chrome,
            onDate: layout.split ? (day) => changeTab(0, day: day) : null,
          ),
        ),
      ],
    );
  }

  // Tab selection only moves the panes. Their descendants still subscribe
  // to ModelScope for course edits, weather and appearance changes.
  Object? _weekInputs, _dayInputs;
  late CardOrigins _weekPager;
  late DayPager _dayPager;

  Widget _week(double barHeight, Json raw, Json style) {
    final inputs = (week, now, barHeight, raw, style.str('wallpaper'));
    if (inputs == _weekInputs) return _weekPager;
    _weekInputs = inputs;
    return _weekPager = CardOrigins(
      key: weekKey,
      child: WeekPager(
        barHeight: barHeight,
        dragging: dragging,
        week: week,
        now: now,
        style: style,
        onChanged: jump,
        onCreate: (slot) => editEntry(context, slot),
        onMove: (e, slot) => moveEntry(context, e, slot),
      ),
    );
  }

  void selectDate(DateTime day) {
    if (date == day) return;
    setState(() => date = day);
    refreshVisibleWeather();
  }

  Widget _today({required bool wide, required double barHeight}) {
    final preview = widget.preview?.style;
    final weather = context.read.prefs.flag('weather', true);
    final inputs = (date, now, wide, barHeight, preview, weather);
    if (inputs == _dayInputs) return _dayPager;
    _dayInputs = inputs;
    return _dayPager = DayPager(
      key: todayKey,
      date: date,
      onChanged: selectDate,
      builder: (day) => TodayBody(
        barHeight: barHeight,
        active: day == date,
        position: dayPosition,
        preview: preview,
        date: day,
        now: now,
        bottom: wide ? 20 : 98,
        weather: weather ? WeatherBadge(now: now) : null,
      ),
    );
  }

  final _alternateThemes = AppThemes();

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final raw = widget.preview?.style ?? m.style;
    final style = visibleScheduleStyle(context, raw);
    final wallpaper = style.str('wallpaper').isNotEmpty;
    final hidden = !wallpaper && raw.str('wallpaper').isNotEmpty;
    final base = ScheduleChrome(context, style);
    final themed = wallpaper || tab == 1 || splitView;
    final dark = hidden || (wallpaper ? base.dark : context.dark);
    final appTheme = Theme.of(context);
    var theme = appTheme;
    if (dark != context.dark) {
      _alternateThemes.update(m.prefs);
      theme = dark ? _alternateThemes.dark : _alternateThemes.light;
    }
    final body = Theme(
      data: wallpaper
          ? theme.copyWith(hintColor: base.ink.withValues(alpha: .74))
          : theme,
      child: Builder(
        builder: (context) {
          final chrome = hidden ? ScheduleChrome(context, style) : base;
          final hinge = verticalHinge(context);
          final away = tab == 1 ? week != m.currentWeek : date != m.today;
          return Scaffold(
            // The Settings scaffold handles the IME. Shrinking the whole
            // workspace would change rail mode while a text field is active.
            resizeToAvoidBottomInset: !tabletSettings,
            backgroundColor: hidden
                ? Colors.black
                : themed
                ? chrome.background
                : context.bg,
            body: singlePanel(
              context,
              HomeScene(
                tab: tab,
                settingsOpen: tabletSettings,
                settingsPage: (start) => Theme(
                  data: appTheme,
                  child: SettingsPage(
                    railInset: start,
                    onExit: () => changeTab(tab),
                  ),
                ),
                week: week,
                away: away,
                style: style,
                preview: widget.preview != null,
                chrome: chrome,
                dragging: dragging,
                gear: gear,
                onSelected: (index) {
                  context.haptic(
                    index == tab ? Haptic.confirm : Haptic.selection,
                  );
                  changeTab(index);
                },
                openSettings: settings,
                buildToday: _today,
                buildWeek: (height) => _week(height, raw, style),
                buildHeader: (page, layout, width) =>
                    topbar(context, page, layout, width, style),
              ),
              enabled: hinge == null || m.comparing,
            ),
          );
        },
      ),
    );
    if (widget.preview != null) {
      return ExcludeSemantics(child: IgnorePointer(child: body));
    }
    return PopScope(
      canPop: !tabletSettings && !sidebarOpen && tab == m.startTab,
      onPopInvokedWithResult: (popped, result) {
        if (popped || tabletSettings || menus.any((menu) => menu.isOpen)) {
          return;
        }
        if (sidebarOpen) {
          m.put('tabletNav', TabletMode.rail.index);
        } else {
          changeTab(m.startTab);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(
          darkSurface: tabletSettings
              ? context.dark
              : hidden || (themed ? base.dark : context.dark),
        ),
        child: gear.behind(body, dark: context.dark),
      ),
    );
  }
}
