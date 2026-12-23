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
import 'tablet_navigation.dart';
import 'appearance.dart';
import 'actions.dart';
import 'editor.dart';
import 'today.dart';
import 'day_pager.dart';
import 'week_pager.dart';
import 'drag_preview.dart';
import 'settings.dart';
import 'settings_route.dart';
import 'catalog.dart';
import 'schedule_menu.dart';
import 'chrome.dart';
import 'weather.dart';
import 'minute_timer.dart';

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
  final gearKey = GlobalKey(debugLabel: 'settings button');
  final weekKey = GlobalKey(debugLabel: 'week view');
  final dragging = ValueNotifier<WeekDrag?>(null);
  final dayPosition = DayPosition();
  final todayKey = GlobalKey(debugLabel: 'day view');
  late DateTime semesterStart;
  late int baseWeek;
  late final clock = MinuteTimer(() => context.read.clock(), tick);
  late final device = context.read.device;
  bool deviceActive = false;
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
      void openPage(Object? page) {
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
    final alongside = TabletLayout.of(context).split;
    final firstVisible = !splitView && alongside;
    splitView = alongside;
    if (widget.preview != null) return;
    final returning = !routeVisible;
    routeVisible = ModalRoute.isCurrentOf(context) != false;
    if (followDay(now) || firstVisible || returning) refreshVisibleWeather();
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
      tick();
      clock.start();
      unawaited(context.read.refreshAccent());
      context.read.refreshSystem();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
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
    dragging.dispose();
    WidgetsBinding.instance.removeObserver(this);
    clock.stop();
    if (deviceActive) device.onEvent(null);
    super.dispose();
  }

  void changeTab(int i, {DateTime? day}) {
    if (menus[tab].isOpen) menus[tab].close();
    if (context.read.comparing) i = 1;
    if (context.read.prefs.flag('haptic', true)) {
      HapticFeedback.selectionClick();
    }

    if (tab == i && i == 1 && day == null) jump(context.read.currentWeek);
    setState(() {
      if (day != null) {
        date = day;
      } else if (tab == i && i == 0) {
        date = now.date;
      }
      tab = i;
    });
    if (i == 0) refreshVisibleWeather();
  }

  void jump(int value) {
    final destination = value.clamp(1, context.read.schedule.weeks);
    if (week != destination) setState(() => week = destination);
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
    if (ModalRoute.isCurrentOf(context) == false) return;
    final before = schedule.start;
    final source = entryAnchor(gearKey.currentContext);
    if (source == null) {
      await context.push(const SettingsPage());
    } else {
      await Navigator.of(context).push(
        SettingsRoute(
          source: gearKey,
          initial: source,
          animate: !MediaQuery.disableAnimationsOf(context),
          builder: (_) => const SettingsPage(),
        ),
      );
    }
    if (mounted && (schedule.start != before || week > schedule.weeks)) {
      jump(context.read.currentWeek);
    }
  }

  Widget topbar(int page, TabletLayout layout, double width) {
    final wide = layout.tablet;
    final floating = wide && layout.floating;
    final style = widget.preview?.style ?? context.model.style;
    final isWeek = page == 1;
    final chrome = ScheduleChrome(
      context,
      isWeek || style.str('wallpaper').isNotEmpty ? style : const {},
    );
    Widget glyph(NexioSymbol symbol, String label, VoidCallback tap) =>
        SizedBox(
          width: 51,
          child: Center(
            child: NexioPress(
              label: context.tr(label),
              onTap: tap,
              child: ScheduleGlyph(symbol, chrome: chrome),
            ),
          ),
        );
    final title = isWeek ? weekName(week) : context.dayLabel(date);
    final center = isWeek && !floating && width >= (wide ? 440 : 320);
    final tools = wide && width >= 296 && !context.model.comparing;
    final appearance = tools && width >= 520;
    final mode = isWeek ? 'timeline' : 'dayTimeline';
    final isTimeline = style.flag(mode);
    return ScheduleHeader(
      title: title,
      chrome: chrome,
      compact: layout.compact,
      center: center,
      onTap: () => pick(page),
      leading: center && context.model.prefs.flag('weather', true)
          ? WeatherBadge(now: now, compact: true, color: chrome.muted)
          : null,
      actions: [
        if (isWeek && !context.model.comparing)
          glyph(
            NexioSymbol.convertFile,
            '切换课表',
            () => context.push(const CatalogPage()),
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
            isTimeline ? NexioSymbol.gridView : NexioSymbol.months,
            isTimeline ? (isWeek ? '周视图' : '日视图') : '时间轴视图',
            () => ScheduleMenu.selectView(context.read, isWeek, !isTimeline),
          ),
        if (!layout.split || tab == page)
          ScheduleMenu(
            controller: menus[page],
            preview: widget.preview?.style,
            isWeek: isWeek,
            week: week,
            openSettings: settings,
          ),
      ],
    );
  }

  // Tab selection only moves the panes. Their descendants still subscribe
  // to ModelScope for course edits, weather and appearance changes.
  Object? _weekInputs, _dayInputs;
  late WeekPager _weekPager;
  late DayPager _dayPager;

  Widget _week(double barHeight) {
    final style = widget.preview?.style ?? context.read.style;
    final inputs = (week, now, barHeight, style);
    if (inputs == _weekInputs) return _weekPager;
    _weekInputs = inputs;
    return _weekPager = WeekPager(
      barHeight: barHeight,
      key: weekKey,
      dragging: dragging,
      week: week,
      now: now,
      style: style,
      onChanged: jump,
      onCreate: (slot) => editEntry(context, slot),
      onEvents: (e, long, rect) => showEvents(context, e, long, anchor: rect),
      onMove: (e, slot) => moveEntry(context, e, slot),
      onDate: (d) => changeTab(0, day: d),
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

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final style = widget.preview?.style ?? m.style;
    final wallpaper = style.str('wallpaper').isNotEmpty;
    final chrome = ScheduleChrome(context, style);
    final background = chrome.background;
    final hinge = verticalHinge(context);
    final themed = wallpaper || tab == 1 || splitView;
    final away = tab == 1 ? week != m.currentWeek : date != m.today;
    final scaffold = Scaffold(
      backgroundColor: themed ? background : context.bg,
      body: singlePanel(
        context,
        HomeScene(
          tab: tab,
          week: week,
          away: away,
          style: style,
          preview: widget.preview != null,
          chrome: chrome,
          dragging: dragging,
          gearKey: gearKey,
          onSelected: changeTab,
          openSettings: settings,
          buildToday: _today,
          buildWeek: _week,
          buildHeader: topbar,
        ),
        enabled: hinge == null || m.comparing,
      ),
    );
    final theme = !wallpaper || chrome.dark == context.dark
        ? Theme.of(context)
        : AppThemes.build(
            m.prefs,
            chrome.dark ? Brightness.dark : Brightness.light,
          );
    final body = Theme(
      data: wallpaper
          ? theme.copyWith(
              hintColor: chrome.ink.withValues(alpha: .74),
              colorScheme: theme.colorScheme.copyWith(
                primary: Color.lerp(
                  theme.colorScheme.primary,
                  chrome.dark ? Colors.white : Colors.black,
                  chrome.dark ? .5 : .34,
                ),
              ),
            )
          : theme,
      child: scaffold,
    );
    if (widget.preview != null) {
      return ExcludeSemantics(child: IgnorePointer(child: body));
    }
    return PopScope(
      canPop: tab == m.startTab,
      onPopInvokedWithResult: (popped, result) {
        if (popped || menus.any((menu) => menu.isOpen)) return;
        changeTab(m.startTab);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(darkSurface: themed ? chrome.dark : context.dark),
        child: body,
      ),
    );
  }
}
