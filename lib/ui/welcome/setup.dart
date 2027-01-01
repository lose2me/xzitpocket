part of '../onboarding.dart';

// Use the same inner width for the language morph, setup list and footer.
class _SetupPanel extends StatelessWidget {
  const _SetupPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final limit = width <= 600
        ? width
        : 600 + .28 * math.min(600.0, width - 600);
    return SafeArea(
      top: false,
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: limit),
          child: child,
        ),
      ),
    );
  }
}

class _SetupFooter extends StatelessWidget {
  const _SetupFooter({
    required this.step,
    required this.agreed,
    required this.toggle,
    required this.advance,
  });
  final _Step step;
  final bool agreed;
  final VoidCallback toggle;
  final VoidCallback? advance;
  static final _buttonTheme = nexioTheme(accent: const Color(0xff4a92fb));

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final short = height < 600;
    final inset = step == _Step.terms ? 18.0 : 28.0;
    final nav = MediaQuery.viewPaddingOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height * .60),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            inset,
            step == _Step.terms ? 14 : 10,
            inset,
            short ? nav + 10 : nav + 38,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0x00ffffff),
                Colors.white.withValues(alpha: step == _Step.done ? 0 : .92),
              ],
              stops: const [0, .19],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (step == _Step.terms)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: NexioPress(
                    onTap: toggle,
                    child: Semantics(
                      checked: agreed,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: agreed
                                  ? nexioBlue
                                  : const Color(0xfff2f2f2),
                            ),
                            child: agreed
                                ? const NexioIcon(
                                    NexioSymbol.check,
                                    color: Colors.white,
                                    size: 20,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              context.tr('我已阅读并同意《Nexio课程表隐私政策》'),
                              style: const TextStyle(
                                fontSize: 14,
                                height: 20 / 14,
                                letterSpacing: 0,
                                color: Color(0xe6000000),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (step == _Step.done)
                NexioPress(
                  onTap: advance,
                  child: SoftGlass(
                    tint: const Color(0x99ffffff),
                    child: SizedBox(
                      height: 50,
                      child: Center(
                        child: Text(context.tr('开始使用'), style: heading),
                      ),
                    ),
                  ),
                )
              else
                Theme(
                  data: _buttonTheme,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 28 - inset),
                    child: NexioButton(context.tr('继续'), onPressed: advance),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Setup extends StatelessWidget {
  const _Setup({
    super.key,
    required this.step,
    required this.back,
    required this.footer,
  });
  final _Step step;
  final VoidCallback back;
  final Widget footer;

  @override
  Widget build(BuildContext context) => _SetupPanel(
    child: _SetupLayout(
      step: step,
      back: back,
      footer: footer,
      rows: [
        if (step == _Step.terms)
          NexioCard(
            children: [
              NexioPress(
                onTap: () => context.push(const PrivacyPage()),
                child: _SetupRow(
                  context.tr('《Nexio 课程表隐私政策》'),
                  trailing: const NexioIcon(
                    NexioSymbol.chevronForward,
                    size: 20,
                    color: Color(0x33000000),
                  ),
                ),
              ),
            ],
          )
        else
          const _InitialPreferences(),
      ],
    ),
  );
}

class _SetupRow extends StatelessWidget {
  const _SetupRow(this.label, {this.trailing});
  _SetupRow.language(int index, bool selected)
    : this(
        languages[index],
        trailing: selected
            ? const NexioIcon(NexioSymbol.check, color: nexioBlue, size: 21)
            : null,
      );

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 60),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xe6000000),
              fontSize: 17,
              letterSpacing: 0,
              fontWeight: FontWeight.w400,
              height: 1.32,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class _InitialPreferences extends StatelessWidget {
  const _InitialPreferences();

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    return Column(
      children: [
        NexioCard(
          children: [
            ToggleTile(
              '显示天气',
              m.prefs.flag('weather', true),
              (v) => m.put('weather', v),
              subtitle: '今日页与课表顶栏的天气显示',
              verticalPadding: 12,
            ),
          ],
        ),
        const SizedBox(height: 10),
        NexioCard(
          children: [
            const MaterialOption(),
            HomeOptions(showPredictiveBack: Device.android),
          ],
        ),
      ],
    );
  }
}

/// Header spacing is shared with the expanding language button.
class _SetupMetrics {
  const _SetupMetrics(this.media, this.language);
  final MediaQueryData media;
  final bool language;
  bool get short => media.size.height < 600;
  double get top => media.padding.top;
  double get inset => short
      ? math.max(24 - top, 8)
      : (language ? 26 : 43) + math.max(66 - top, 10);
  double get title => short
      ? 68
      : language
      ? 96
      : 42;
  double get firstCardTop => top + inset + title + (short ? 0 : 104);
  double get backTop =>
      short ? top + 6 : math.max(48, top + (language ? -14 : 7));
}

class _SetupLayout extends StatelessWidget {
  const _SetupLayout({
    required this.step,
    required this.back,
    required this.footer,
    required this.rows,
    this.clock,
    this.controller,
  });
  final _Step step;
  final VoidCallback back;
  final Widget footer;
  final List<Widget> rows;
  final LanguageMotion? clock;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final metrics = _SetupMetrics(
      MediaQuery.of(context),
      step == _Step.language,
    );
    final (asset, title) = switch (step) {
      _Step.language => ('language', '设置语言'),
      _Step.terms => ('terms', '协议与声明'),
      _ => ('basic_settings', '基础设置'),
    };
    final intro = clock?.heading ?? 1.0;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: metrics.top),
                child: ListView(
                  controller: controller,
                  primary: false,
                  physics: bounce,
                  padding: EdgeInsets.fromLTRB(28, metrics.inset, 28, 22),
                  children: [
                    Opacity(
                      opacity: intro,
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          (clock?.offset ?? 0) * metrics.media.size.height,
                        ),
                        child: Column(
                          children: [
                            if (!metrics.short)
                              SizedBox(
                                height: 86,
                                child: Center(
                                  child: LottieBuilder(
                                    lottie: BundledAnimation(asset),
                                    height: 70,
                                    width: 70,
                                    animate: !reduce,
                                    repeat: false,
                                    frameRate: FrameRate.composition,
                                  ),
                                ),
                              ),
                            SizedBox(
                              height: metrics.title,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: metrics.short ? 32 : 0,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _StepSwitch(
                                    title: true,
                                    child: Text(
                                      context.tr(title),
                                      key: ValueKey(context.tr(title)),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Color(0xe6000000),
                                        fontSize: 32,
                                        height: 42 / 32,
                                        letterSpacing: 0,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (step != _Step.language) ...[
                              const SizedBox(height: 2),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Text(
                                  context.tr(
                                    step == _Step.terms
                                        ? '您需要同意《Nexio课程表隐私政策》才可继续使用本应用，我们将严格遵守相关法律法规和该政策以保护您的个人信息。'
                                        : '以下选项会作为应用的初始偏好，之后随时可以在设置里修改。',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0x66000000),
                                    fontSize: 14,
                                    height: 20 / 14,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                            ] else if (!metrics.short)
                              const SizedBox(height: 18),
                          ],
                        ),
                      ),
                    ),
                    ...rows,
                  ],
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(
                0,
                (clock?.exit ?? 0) * .62 * metrics.media.size.height,
              ),
              child: Opacity(opacity: clock?.next ?? 1, child: footer),
            ),
          ],
        ),
        Positioned(
          top: metrics.backTop,
          left: 16,
          child: Opacity(
            opacity: clock?.action ?? 1,
            child: SoftGlass(
              radius: 22,
              blur: 8,
              tint: const Color(0x66ffffff),
              child: SizedBox.square(
                dimension: 42,
                child: IconButton(
                  tooltip: context.tr('返回'),
                  onPressed: back,
                  padding: EdgeInsets.zero,
                  icon: const NexioIcon(
                    NexioSymbol.chevronBackward,
                    size: 24,
                    color: Color(0xff171717),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
