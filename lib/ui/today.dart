import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'dart:async';
import 'dart:math' as math;
import '../data/translations.dart';
import '../domain/briefing.dart';
import '../domain/countdown.dart';
import 'briefing/art.dart';
import '../domain/day.dart';
import '../domain/schedule.dart';
import 'actions.dart';
import 'card_origins.dart';
import 'chrome.dart';
import 'class_end.dart';
import 'day_timeline.dart';
import 'kit.dart';
import 'agenda_marks.dart';
import 'day_pager.dart';

part 'day_summary.dart';
part 'assistant_card.dart';

class TodayBody extends StatelessWidget {
  const TodayBody({
    super.key,
    required this.date,
    required this.now,
    this.weather,
    this.preview,
    this.bottom = 120,
    this.barHeight = 0,
    this.active = true,
    this.position,
  });
  final DateTime date, now;
  final Json? preview;
  final Widget? weather;
  final double bottom, barHeight;
  final bool active;
  final DayPosition? position;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final style = visibleScheduleStyle(context, preview ?? m.style);
    final timetable = m.schedule.day(date);
    final plan = DayPlan(
      timetable: timetable,
      now: now,
      today: timetable.entries(agenda: m.library.agenda),
      yesterday: m.entries(date.addDays(-1)),
    );
    final body = CardOrigins(
      child: LayoutBuilder(
        builder: (context, box) {
          final timeline = style.flag('dayTimeline');
          // Two phone-width panes still fit beside the 88 dp tablet rail
          // in portrait. Measure the pane after the rail or hinge is removed.
          const minPaneWidth = 336.0;
          final split =
              box.maxWidth >= 2 * minPaneWidth &&
              box.maxHeight - barHeight >= DayTimeline.compactHeight &&
              (!timeline || plan.current);
          final summary = _DaySummary(
            // Move the same countdown and pager between the list and side pane.
            key: GlobalObjectKey(context),
            active: active,
            plan: plan,
            style: style,
            pinned: timeline && !split,
            weather: weather,
            preview: preview != null,
          );
          final top = barHeight + (split ? 28 : 0);
          final list = timeline
              ? DayTimeline(
                  plan: plan,
                  active: active,
                  position: position,
                  barHeight: top,
                  header: split ? null : summary,
                  bottom: bottom,
                  style: style,
                )
              : NexioTopBarScroll(
                  active: active,
                  child: _TodayList(
                    active: active,
                    position: position,
                    barHeight: top,
                    plan: plan,
                    style: style,
                    header: split ? null : summary,
                    bottom: bottom,
                  ),
                );
          if (!split) return list;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              spacing: 24,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: NexioTopBarScroll(
                    active: active,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(
                        top: top,
                        bottom: bottom + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: summary,
                    ),
                  ),
                ),
                Expanded(child: list),
              ],
            ),
          );
        },
      ),
    );
    if (!plan.current || position == null) return body;
    return _CurrentDay(active: active, child: body);
  }
}

// Only keep today's pager slot. Returning from an adjacent date must not
// recreate the course carousel or restart the progress light (#140).
class _CurrentDay extends StatefulWidget {
  const _CurrentDay({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_CurrentDay> createState() => _CurrentDayState();
}

class _CurrentDayState extends State<_CurrentDay>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(enabled: widget.active, child: widget.child);
  }
}

class _TodayList extends StatefulWidget {
  const _TodayList({
    required this.active,
    required this.position,
    required this.barHeight,
    required this.plan,
    required this.style,
    required this.header,
    required this.bottom,
  });
  final DayPlan plan;
  final Json style;
  final Widget? header;
  final double bottom, barHeight;
  final bool active;
  final DayPosition? position;

  @override
  State<_TodayList> createState() => _TodayListState();
}

class _TodayListState extends State<_TodayList> {
  late final scroll = ScrollController(
    initialScrollOffset: widget.position?.list ?? 0,
    keepScrollOffset: false,
  )..addListener(remember);

  void remember() {
    final p = scroll.position;
    if (widget.active && p.maxScrollExtent > 0 && !p.outOfRange) {
      widget.position?.list = p.pixels;
    }
  }

  @override
  void didUpdateWidget(_TodayList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active || !widget.active || !widget.plan.current) return;
    final offset = widget.position?.list;
    if (offset == null || scroll.offset == offset) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        scroll.jumpTo(offset.clamp(0.0, scroll.position.maxScrollExtent));
      }
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan, style = widget.style, header = widget.header;
    const labels = ['昨天开始', '上午课程', '下午课程', '晚上课程'];
    final holiday = plan.holiday;
    final empty = holiday != null && !holiday.workday
        ? (plan.current ? '今天是假期，好好休息吧！' : '这天是假期')
        : (plan.current ? '今天没有课程，好好休息吧！' : '这天没有课程');
    final glass = context.usesWallpaperGlass(style);
    Widget pill(String label) => _DayCard(
      style: style,
      radius: 24,
      background: Colors.white.withValues(alpha: context.dark ? .1 : .8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        context.tr(label),
        style: TextStyle(
          fontWeight: FontWeight.w500,
          height: 19 / 14,
          letterSpacing: 0,
          color: !glass
              ? const Color(0xff8f9cae)
              : context.dark
              ? Colors.white.withValues(alpha: .6)
              : Colors.black.withValues(alpha: .5),
          fontSize: 14,
        ),
      ),
    );
    return CustomScrollView(
      controller: scroll,
      dragStartBehavior: DragStartBehavior.down,
      key: ValueKey(plan.date),
      physics: MiuixBounce.fromDown,
      slivers: [
        SliverPadding(
          padding: header == null
              ? EdgeInsets.only(top: widget.barHeight, bottom: 12)
              : EdgeInsets.fromLTRB(16, 16 + widget.barHeight, 16, 12),
          sliver: SliverList.list(
            children: [
              ?header,
              for (int i = 0; i < plan.sections.length; i++)
                if (plan.sections[i].isNotEmpty) ...[
                  Padding(
                    padding: EdgeInsets.only(
                      top:
                          header == null &&
                              i == plan.sections.indexWhere((g) => g.isNotEmpty)
                          ? 6
                          : 18,
                      bottom: 6,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: pill(labels[i]),
                    ),
                  ),
                  for (final (j, chain) in plan.sections[i].indexed) ...[
                    if (j > 0) smallGap,
                    if (chain.length == 1)
                      _TodayEvent(chain.first, plan.now, style)
                    else
                      _Conflict(
                        children: [
                          for (final event in chain)
                            _TodayEvent(event, plan.now, style),
                        ],
                      ),
                  ],
                ],
            ],
          ),
        ),
        if (plan.events.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Align(
              alignment: const Alignment(0, -.35),
              child: pill(empty),
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: widget.bottom + MediaQuery.paddingOf(context).bottom,
          ),
        ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.style,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.radius = 22,
    this.pinned = false,
    this.highlight = false,
    this.background,
    this.stripe,
  });
  final Json style;
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool pinned, highlight;
  final Color? background, stripe;

  @override
  Widget build(BuildContext context) {
    final live = pinned && context.glass != GlassMaterial.solid;
    Widget content = Padding(padding: padding, child: child);
    if (stripe != null) content = AgendaStripe(color: stripe!, child: content);
    if (live || context.usesWallpaperGlass(style)) {
      // The pinned summary samples the live timeline, not the cached wallpaper.
      return ScheduleGlass(
        style: style,
        radius: radius,
        shared: !live,
        tint: ScheduleChrome(
          context,
          style,
        ).surface(style, highlight: highlight),
        child: content,
      );
    }
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(color: background ?? context.card, child: content),
    );
  }
}

class _Conflict extends StatelessWidget {
  const _Conflict({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final red = Theme.of(context).colorScheme.error;
    return Stack(
      children: [
        Positioned(
          left: 1.5,
          top: 12,
          bottom: 0,
          width: 3,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: red.withValues(alpha: .5),
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 9,
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: red, shape: BoxShape.circle),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                child: Text(
                  context.fmt('时间冲突 %d 门', [children.length]),
                  style: TextStyle(
                    color: context.summaryColor,
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    height: 16 / 12,
                  ),
                ),
              ),
              for (final (i, child) in children.indexed) ...[
                if (i > 0) const SizedBox(height: 4),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TodayEvent extends StatelessWidget {
  const _TodayEvent(this.event, this.now, this.style);
  final Occurrence event;
  final DateTime now;
  final Json style;
  @override
  Widget build(BuildContext context) {
    final e = event;
    final finished = !e.end.isAfter(now);
    final active = !e.start.isAfter(now) && !finished;
    final exam = e.agenda?.exam == true;
    final meta = [
      if (!exam)
        e.course == null
            ? context.timeSpan(e.span)
            : context.section(e.course!),
      if (style.flag('room', true)) e.room,
      if (exam)
        e.seatOf(context)
      else if (style.flag('teacher', true))
        e.teacher,
    ].where((s) => s.isNotEmpty).join(exam ? ' ' : '｜');
    final title = Text(
      e.title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w500,
        height: 25 / 17,
        letterSpacing: 0,
      ),
    );
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (exam)
          Row(
            children: [
              ExamTicket(tint: e.tintOf(context)),
              const SizedBox(width: 6),
              Expanded(child: title),
            ],
          )
        else
          title,
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            meta,
            style: TextStyle(
              fontSize: 14,
              height: 19 / 14,
              letterSpacing: 0,
              color: context.summaryColor,
            ),
          ),
        ],
        if (e.note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            e.note,
            style: TextStyle(
              fontSize: 13,
              letterSpacing: 0,
              color: context.accent,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    final duration = Text(
      context.timeSpan(e.span),
      style: TextStyle(
        fontSize: 15,
        height: 18 / 15,
        letterSpacing: 0,
        color: context.accent,
      ),
    );
    final status = Text(
      context.tr(
        active
            ? '正在进行'
            : finished
            ? '已结束'
            : '未开始',
      ),
      style: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        letterSpacing: 0,
        color: active ? context.accent : context.actionColor,
      ),
    );
    return CardOrigin(
      e,
      child: NexioPress(
        onTap: () =>
            showEvents(context, [e], false, anchor: entryAnchor(context)),
        child: _DayCard(
          style: style,
          stripe: e.agenda?.exam == false ? e.tintOf(context) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              LayoutBuilder(
                builder: (c, box) {
                  if (box.maxWidth < 232 ||
                      MediaQuery.textScalerOf(c).scale(15) > 19) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        name,
                        smallGap,
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [duration, status],
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: name),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * .43,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            duration,
                            const SizedBox(height: 6),
                            status,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
