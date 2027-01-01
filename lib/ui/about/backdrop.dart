import '../kit.dart';

class AboutBackdrop extends StatefulWidget {
  const AboutBackdrop({
    super.key,
    required this.scroll,
    required this.identity,
  });
  final ScrollController scroll;
  final Future<Json> identity;
  @override
  State<AboutBackdrop> createState() => _BackdropState();
}

class _BackdropState extends State<AboutBackdrop>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    upperBound: 86400,
    duration: const Duration(days: 1),
  );
  Animation<double>? navigation;
  bool visible = false;
  double get progress => widget.scroll.hasClients
      ? (widget.scroll.offset / 340).clamp(0.0, 1.0)
      : 0;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    navigation?.removeStatusListener(_status);
    navigation = route?.animation;
    navigation?.addStatusListener(_status);
    visible =
        route?.isCurrent != false &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  void _status(AnimationStatus status) => _sync();

  void _sync() {
    final active =
        visible &&
        progress < 1 &&
        (navigation == null || navigation!.isCompleted);
    if (active == clock.isAnimating) return;
    if (active) {
      clock.repeat();
    } else {
      clock.stop();
    }
  }

  @override
  void dispose() {
    navigation?.removeStatusListener(_status);
    widget.scroll.removeListener(_sync);
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(9),
      child: Image.asset(
        'assets/images/app_mark.webp',
        width: 88,
        height: 88,
        cacheWidth: 264,
      ),
    );
    final name = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'Nexio Schedule',
        style: TextStyle(
          fontSize: 35,
          fontWeight: FontWeight.bold,
          height: 1.18,
          color: context.glass == GlassMaterial.solid
              ? context.ink
              : context.dark
              ? const Color(0xffeccee8)
              : const Color(0xff983b86),
        ),
      ),
    );
    final version = FutureBuilder<Json>(
      future: widget.identity,
      builder: (c, s) => Text(
        'v${s.data?.str('app_version', '3.0.0') ?? '3.0.0'}',
        style: TextStyle(fontSize: 14, color: c.summaryColor),
      ),
    );
    final pad = MediaQuery.paddingOf(context);
    final tablet = MediaQuery.sizeOf(context).shortestSide >= 600;
    final flow = NexioFlowBackground.os3(
      seconds: clock,
      dark: context.dark,
      tablet: tablet,
      base: context.bg,
    );
    final top = pad.top + 144;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: widget.scroll,
          child: flow,
          builder: (c, background) {
            final p = progress;
            Widget fade(double from, Widget child) {
              final f = ((p - from) / .15).clamp(0.0, 1.0);
              return Opacity(
                opacity: 1 - f,
                child: Transform.scale(scale: 1 - .05 * f, child: child),
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                Opacity(opacity: 1 - p, child: background),
                Positioned(
                  top: top,
                  left: 24,
                  right: 24,
                  child: Column(
                    children: [
                      fade(
                        .35,
                        SizedBox.square(
                          dimension: 100,
                          child: Center(child: logo),
                        ),
                      ),
                      gap,
                      fade(
                        .20,
                        context.glass == GlassMaterial.solid || p >= .35
                            ? name
                            : NexioFlowInk(
                                background: flow,
                                viewport: box.biggest,
                                topCenter: Offset(box.maxWidth / 2, top + 112),
                                dark: context.dark,
                                child: name,
                              ),
                      ),
                      const SizedBox(height: 5),
                      fade(.05, version),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
