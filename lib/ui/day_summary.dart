part of 'today.dart';

class _DaySummary extends StatelessWidget {
  const _DaySummary({
    super.key,
    required this.plan,
    required this.style,
    required this.preview,
    required this.pinned,
    this.weather,
  });
  final DayPlan plan;
  final Json style;
  final bool preview, pinned;
  final Widget? weather;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final phrases = Translations.today;
    final language = Strings.of(context);
    final lessons = plan.lessons;
    final holiday = plan.holiday, nextHoliday = plan.nextHoliday;
    final reminders = object(m.prefs['reminders']);
    final flip = WidgetDays(
      reminders,
      const {},
    ).tomorrowAt(plan.date, plan.events);
    final tomorrow = plan.current && flip != null && !plan.now.isBefore(flip)
        ? m
              .entries(plan.date.addDays(1))
              .where((e) => e.agenda == null)
              .toList()
        : null;
    final tips = [
      if (holiday != null)
        '${holiday.name} ${context.tr(holiday.workday ? '调休上课' : '休息日')}',
      if (plan.current)
        phrases.tip(
          lessons,
          language,
          showRoom: style.flag('room', true),
          tomorrow: tomorrow,
        ),
      if (nextHoliday != null)
        context.fmt('距%s还有%d天', [
          nextHoliday.name,
          nextHoliday.start.daysFrom(plan.date),
        ]),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DayCard(
          pinned: pinned,
          style: style,
          padding: const EdgeInsets.all(16),
          child: Text(
            plan.current && plan.exams > 0
                ? plan.exams == 1
                      ? context.tr('今天有 1 场考试')
                      : context.fmt('今天有 %d 场考试', [plan.exams])
                : phrases.quote(lessons, language),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ),
        if (plan.current) ...[
          gap,
          ClassEndCelebration(
            plan: plan,
            preview: preview,
            child: _AssistantCard(
              plan: plan,
              style: style,
              pinned: pinned,
              preview: preview,
              weather: weather,
              tip: tips.join(' '),
            ),
          ),
        ],
      ],
    );
  }
}

/// Only this label needs a second hand, and only in the last minute.
/// The day plan and the rest of the UI keep the minute-aligned home clock.
class _TimeLeft extends StatefulWidget {
  const _TimeLeft({
    required this.deadline,
    required this.now,
    required this.ongoing,
    required this.preview,
  });
  final DateTime deadline, now;
  final bool ongoing, preview;
  @override
  State<_TimeLeft> createState() => _TimeLeftState();
}

class _TimeLeftState extends State<_TimeLeft> with WidgetsBindingObserver {
  Timer? timer;
  late DateTime now = widget.now;
  bool enabled = true, paused = false;

  @override
  void initState() {
    super.initState();
    if (!widget.preview) WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    enabled = TickerMode.valuesOf(context).enabled;
    schedule();
  }

  @override
  void didUpdateWidget(_TimeLeft oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.now != oldWidget.now) now = widget.now;
    schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    if (!paused && mounted) setState(() => now = context.read.clock());
    schedule();
  }

  void schedule() {
    timer?.cancel();
    if (!enabled || paused || widget.preview) return;
    final ms = widget.deadline.difference(now).inMilliseconds;
    if (ms <= 0 || ms > 60000) return;
    timer = Timer(Duration(milliseconds: 1000 - now.millisecond), () {
      if (!mounted) return;
      setState(() => now = context.read.clock());
      schedule();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.deadline.difference(now).inMilliseconds;
    final minutes = (ms / 60000).ceil();
    final parts = [
      if (minutes >= 60) context.fmt('%d小时', [minutes ~/ 60]),
      if (minutes % 60 != 0) context.fmt('%d分钟', [minutes % 60]),
    ].join(Strings.of(context) == 4 ? ' ' : '');
    final label = ms <= 0
        ? context.tr(widget.ongoing ? '已结束' : '已开始')
        : ms < 60000
        ? context.fmt(widget.ongoing ? '还剩 %d 秒' : '%d 秒后', [
            (ms / 1000).ceil(),
          ])
        : context.fmt(widget.ongoing ? '还剩 %s' : '%s后', [parts]);
    return Text(
      label,
      textAlign: TextAlign.end,
      style: TextStyle(
        fontSize: 13,
        color: context.accent,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}
