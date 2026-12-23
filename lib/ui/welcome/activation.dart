part of '../onboarding.dart';

class _Activation extends StatefulWidget {
  const _Activation({
    required this.open,
    required this.back,
    required this.advance,
    required this.footer,
  });
  final bool open;
  final VoidCallback back, advance;
  final Widget footer;

  @override
  State<_Activation> createState() => _ActivationState();
}

class _ActivationState extends State<_Activation>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
    duration: const Duration(milliseconds: 1500),
    reverseDuration: const Duration(milliseconds: 520),
  );
  final _scroll = ScrollController();
  bool _reduce = false;
  bool _closingFromOpen = false;
  bool _returning = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _progress.value = widget.open ? 1 : 0;
  }

  @override
  void didUpdateWidget(_Activation old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    // The first frame after Back may already be the last reverse frame.
    _returning = old.open;
    if (_reduce) {
      _progress.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _progress.forward();
    } else {
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _closingFromOpen = _progress.isCompleted;
      _progress.reverse();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final metrics = _SetupMetrics(media, true);
    final diameter = metrics.short ? 70.0 : 96.0;
    final bottom = metrics.short ? media.viewPadding.bottom + 18 : 100.0;
    final selected = Strings.of(context);
    final button = NexioPress(
      label: context.tr('继续'),
      onTap: widget.advance,
      child: SoftGlass(
        radius: 60,
        shadow: false,
        blur: 14,
        tint: const Color(0x66ffffff),
        child: SizedBox.square(
          dimension: diameter,
          child: const CustomPaint(painter: ContinueArrow()),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final p = _progress.value;
        final clock = _EntryClock(
          p,
          _closingFromOpen && _progress.status == AnimationStatus.reverse,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (p < 1)
              IgnorePointer(
                ignoring: widget.open || p > 0,
                child: Opacity(
                  opacity: 1 - clock.background,
                  child: WelcomeBackdrop(
                    code: codes[selected],
                    label: context.tr('Nexio课程表'),
                    buttonBottom: bottom,
                    diameter: p == 0 ? diameter : 0,
                    button: p == 0 ? button : null,
                    settled: _returning,
                  ),
                ),
              ),
            if (p > 0)
              SafeArea(
                top: false,
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final origin = Rect.fromCenter(
                          center: Offset(
                            box.maxWidth / 2,
                            box.maxHeight - bottom - diameter / 2,
                          ),
                          width: diameter,
                          height: diameter,
                        );
                        final target = Rect.fromLTWH(
                          28,
                          metrics.firstCardTop,
                          math.max(0, box.maxWidth - 56),
                          60,
                        );
                        final rect = Rect.lerp(origin, target, clock.card)!;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            IgnorePointer(
                              ignoring: !widget.open || clock.card < .97,
                              child: _SetupLayout(
                                step: _Step.language,
                                back: widget.back,
                                footer: widget.footer,
                                clock: clock,
                                controller: _scroll,
                                rows: [
                                  for (int i = 0; i < languages.length; i++)
                                    _LanguageRow(
                                      index: i,
                                      selected: selected == i,
                                      clock: clock,
                                      distance:
                                          origin.center.dy -
                                          target.center.dy -
                                          i * 68,
                                    ),
                                ],
                              ),
                            ),
                            if (clock.card < 1)
                              Positioned.fromRect(
                                rect: rect,
                                child: IgnorePointer(
                                  child: _ExpandingButton(clock.card),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EntryClock {
  _EntryClock(double progress, this.back)
    : ms = back
          ? Curves.fastOutSlowIn.transform(progress) * 1000
          : progress * 1500;
  final double ms;
  final bool back;
  static const _enter = Cubic(.32, .94, .6, 1);
  static const _shape = Cubic(.35, .55, .4, 1);
  double part(double start, double length, [Curve curve = _enter]) =>
      curve.transform(((ms - start) / length).clamp(0.0, 1.0));
  double get background => back ? ms / 1000 : part(0, 750, Curves.easeOut);
  double get heading => part(0, 430);
  double get card => back ? ms / 1000 : part(0, 780, _shape);
  double get next => part(300, 280, Curves.easeOutQuart);
}

class _ExpandingButton extends StatelessWidget {
  const _ExpandingButton(this.progress);
  final double progress;
  @override
  Widget build(BuildContext context) {
    final radius = 20 + 28 * (1 - progress);
    return DecoratedBox(
      key: const ValueKey('language-morph'),
      decoration: ShapeDecoration(
        color: Color.lerp(
          const Color(0x66ffffff),
          const Color(0xd9ffffff),
          progress,
        ),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: Color(0x88ffffff), width: .7),
        ),
      ),
      child: Center(
        child: Opacity(
          opacity: (1 - progress * 3).clamp(0.0, 1.0),
          child: const AspectRatio(
            aspectRatio: 1,
            child: CustomPaint(painter: ContinueArrow()),
          ),
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.index,
    required this.selected,
    required this.clock,
    required this.distance,
  });
  final int index;
  final bool selected;
  final _EntryClock clock;
  final double distance;

  @override
  Widget build(BuildContext context) {
    final start = index * 83.0;
    final first = index == 0;
    final visible = first
        ? (clock.card < 1 ? 0.0 : 1.0)
        : clock.part(start, 300);
    final scale = first
        ? 1.0
        : .6 + .4 * clock.part(start, 330, const Cubic(.4, .8, .74, 1));
    final delta = (clock.ms - start - 83) / 1000;
    final move = first ? 1.0 : WelcomeMotion.spring(delta, .8);
    final blur = first || clock.back || visible == 0
        ? 0.0
        : (80 / MediaQuery.devicePixelRatioOf(context)) *
              (1 - clock.part(start, 200));

    Widget row = NexioCard(
      color: const Color(0xd9ffffff),
      children: [
        Semantics(
          selected: selected,
          child: NexioPress(
            onTap: () => context.read.put('language', index),
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      languages[index],
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w400,
                        height: 1.32,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_rounded,
                      color: nexioBlue,
                      size: 21,
                      weight: 600,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    if (blur > .25) {
      row = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: row,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Transform.translate(
        offset: Offset(0, distance * (1 - move)),
        child: Transform.scale(
          scale: scale,
          child: Opacity(opacity: visible, child: row),
        ),
      ),
    );
  }
}
