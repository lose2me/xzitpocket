part of 'today.dart';

class _AssistantCard extends StatefulWidget {
  const _AssistantCard({
    required this.plan,
    required this.style,
    required this.tip,
    required this.pinned,
    required this.preview,
    required this.weather,
  });
  final DayPlan plan;
  final Json style;
  final String tip;
  final bool pinned, preview;
  final Widget? weather;

  @override
  State<_AssistantCard> createState() => _AssistantCardState();
}

class _AssistantCardState extends State<_AssistantCard> {
  late final pager = PageController(keepPage: false)..addListener(changed);
  int index = 0;
  List<Occurrence> get events => widget.plan.assistant;
  bool get reduce => MediaQuery.disableAnimationsOf(context);

  void changed() {
    final page = pager.page!.round();
    if (page != index) setState(() => index = page);
  }

  void select(int page) {
    if (reduce) {
      pager.jumpToPage(page);
    } else {
      pager.animateToPage(
        page,
        duration: const Duration(milliseconds: 300),
        curve: Curves.fastOutSlowIn,
      );
    }
  }

  @override
  void didUpdateWidget(_AssistantCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (index >= events.length) index = math.max(0, events.length - 1);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final selected = events.isEmpty ? null : events[index];
    final tip = selected?.agenda?.exam == true
        ? context.timeSpan(selected!.span).replaceFirst(' - ', ' – ')
        : plan.lessons.events.isEmpty && plan.exams > 0
        ? ''
        : widget.tip;
    final wall =
        widget.style.str('wallpaper').isNotEmpty &&
        widget.style.flag('cardGlass', true);
    final tint = selected == null
        ? Colors.transparent
        : Color.lerp(
            selected.tintOf(context),
            Colors.white,
            context.dark ? .4 : .55,
          )!.withValues(alpha: wall ? .24 : .1);
    final multi = events.length > 1;
    return _DayCard(
      pinned: widget.pinned,
      style: widget.style,
      padding: EdgeInsets.zero,
      child: AnimatedContainer(
        key: const ValueKey('assistant-tint'),
        duration: reduce ? Duration.zero : const Duration(milliseconds: 420),
        curve: Curves.fastOutSlowIn,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tint.withValues(alpha: 0), tint],
            stops: const [.4, 1],
          ),
        ),
        padding: EdgeInsets.only(
          top: 14,
          bottom: widget.weather == null ? 14 : 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!multi)
              page(context, 0)
            else ...[
              _AssistantPages(
                pager: pager,
                count: events.length,
                index: index,
                builder: page,
              ),
              Center(
                child: SizedBox(
                  height: 12,
                  child: AnimatedBuilder(
                    animation: pager,
                    builder: (context, _) => FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        height: 12,
                        child: NexioPageIndicator(
                          labels: [for (final e in events) e.title],
                          position: pager.hasClients
                              ? pager.page ?? index.toDouble()
                              : index.toDouble(),
                          haptics: context.model.prefs.flag('haptic', true),
                          onSelected: select,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _AssistantTip(tip),
            ),
            if (widget.weather != null)
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 16, top: 6),
                child: widget.weather,
              ),
          ],
        ),
      ),
    );
  }

  Widget page(BuildContext context, int n) {
    final event = events.isEmpty ? null : events[n];
    final plan = widget.plan;
    final style = widget.style;
    final m = context.model;
    final exam = event?.agenda?.exam == true;
    final phase = event == null
        ? null
        : Countdown.active(
            event,
            m.schedule.routine,
            plan.now,
            perSection: m.reminderSettings.flag('perSection'),
          );
    final deadline = phase == null
        ? event?.start
        : event!.date.at(phase.span.end);
    final meta = event == null
        ? ''
        : [
            if (style.flag('room', true)) event.room,
            if (!exam && style.flag('teacher', true)) event.teacher,
            if (exam) event.seatOf(context),
          ].where((s) => s.isNotEmpty).join(exam ? ' ' : '｜');
    final label = switch (phase?.section) {
      0 => context.tr('课间休息'),
      null => context.tr(phase == null ? '下节课' : '正在上课'),
      final section => context.fmt('第%d节', [section]),
    };
    final accent = context.accent;
    final multiple = events.length > 1;
    final progress = phase == null
        ? null
        : (1 -
                  deadline!.difference(plan.now).inMilliseconds /
                      (60000 * phase.span.duration))
              .clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: NexioPress(
        onTap: event == null
            ? null
            : () => showEvents(
                context,
                [event],
                false,
                anchor: entryAnchor(context),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (event != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (exam)
                    ExamTicket(tint: accent)
                  else
                    Flexible(
                      child: NexioPress(
                        onTap: multiple
                            ? () => select((n + 1) % events.length)
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: ShapeDecoration(
                            shape: const StadiumBorder(),
                            color: accent.withValues(alpha: .14),
                          ),
                          child: Text(
                            multiple
                                ? '$label ${n + 1}/${events.length}'
                                : label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TimeLeft(
                      deadline: deadline!,
                      now: plan.now,
                      ongoing: phase != null,
                      preview: widget.preview,
                    ),
                  ),
                ],
              ),
              smallGap,
            ],
            Text(
              event?.title ??
                  context.tr(
                    plan.lessons.events.isEmpty && plan.exams == 0
                        ? '今日无课，批准躺平'
                        : '当前无课',
                  ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                meta,
                maxLines: exam ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: context.summaryColor),
              ),
            ],
            Padding(
              key: const ValueKey('course-rule'),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: NexioProgressBar(progress: progress),
            ),
          ],
        ),
      ),
    );
  }
}

/// All overlapping courses use the height of their tallest visible neighbour.
/// The horizontal viewport owns the gesture inside the card and leaves
/// vertical scrolling to the enclosing day.
class _AssistantPages extends StatelessWidget {
  const _AssistantPages({
    required this.pager,
    required this.count,
    required this.index,
    required this.builder,
  });
  final PageController pager;
  final int count, index;
  final IndexedWidgetBuilder builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, box) {
      final edge = math.min(16 / box.maxWidth, 1 / 3);
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: LinearGradient(
          colors: const [
            Colors.transparent,
            Color(0x40000000),
            Colors.black,
            Colors.black,
            Color(0x40000000),
            Colors.transparent,
          ],
          stops: [0, edge * .5, edge, 1 - edge, 1 - edge * .5, 1],
        ).createShader,
        child: SingleChildScrollView(
          key: const ValueKey('assistant-pages'),
          scrollDirection: Axis.horizontal,
          controller: pager,
          physics: const PageScrollPhysics(),
          dragStartBehavior: DragStartBehavior.down,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < count; i++)
                SizedBox(
                  width: box.maxWidth,
                  child: (i - index).abs() > 1
                      ? null
                      : TickerMode(enabled: i == index, child: builder(c, i)),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _AssistantTip extends StatefulWidget {
  const _AssistantTip(this.text);
  final String text;

  @override
  State<_AssistantTip> createState() => _AssistantTipState();
}

class _AssistantTipState extends State<_AssistantTip> {
  bool visible = false;

  @override
  void initState() {
    super.initState();
    // Android places the timeline before expanding the first smart tip.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final text = visible || reduce ? widget.text : '';
    final label = text.isEmpty
        ? const SizedBox(width: double.infinity)
        : SizedBox(
            key: ValueKey(text),
            width: double.infinity,
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, height: kTextHeightNone),
            ),
          );
    if (reduce) return label;
    return AnimatedSize(
      key: const ValueKey('assistant-tip'),
      duration: const Duration(milliseconds: 300),
      curve: Curves.fastOutSlowIn,
      alignment: Alignment.topLeft,
      clipBehavior: Clip.none,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        reverseDuration: const Duration(milliseconds: 160),
        switchInCurve: Curves.fastOutSlowIn,
        switchOutCurve: Curves.fastOutSlowIn,
        layoutBuilder: (current, previous) => Stack(
          clipBehavior: Clip.none,
          alignment: AlignmentDirectional.topStart,
          children: [
            for (final child in previous)
              PositionedDirectional(top: 0, start: 0, end: 0, child: child),
            ?current,
          ],
        ),
        child: label,
      ),
    );
  }
}
