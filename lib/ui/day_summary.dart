part of 'today.dart';

class _DaySummary extends StatelessWidget {
  const _DaySummary({
    super.key,
    required this.plan,
    required this.style,
    required this.preview,
    required this.pinned,
    required this.active,
    this.weather,
  });
  final DayPlan plan;
  final Json style;
  final bool preview, pinned, active;
  final Widget? weather;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final language = Strings.of(context);
    final briefing = Briefing.resolve(
      plan,
      m.library.agenda,
      Translations.language(language),
    );
    final decorated = briefing.motifs.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DayCard(
          pinned: pinned,
          highlight: true,
          style: style,
          padding: EdgeInsets.zero,
          child: Stack(
            children: [
              if (decorated)
                Positioned.fill(
                  child: BriefingArt(
                    motifs: briefing.motifs,
                    day: briefing.day,
                    total: briefing.total,
                    dark: context.dark,
                    active: active && !preview,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  decorated ? BriefingArt.reserve : 16,
                  15,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      briefing.title,
                      key: const ValueKey('briefing-title'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        height: 26 / 18,
                        letterSpacing: 0,
                      ),
                    ),
                    if (briefing.note.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        briefing.note,
                        style: TextStyle(
                          fontSize: 14,
                          height: 20 / 14,
                          letterSpacing: 0,
                          color: context.summaryColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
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
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !enabled && !paused && !widget.preview) {
      now = context.read.clock();
    }
    enabled = visible;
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
