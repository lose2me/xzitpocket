part of '../onboarding.dart';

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
    final nav = MediaQuery.viewPaddingOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height * .60),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            28,
            step == _Step.terms ? 14 : 10,
            28,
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
                  padding: const EdgeInsets.only(bottom: 16),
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
                                  : const Color(0xfff0f0f0),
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
                              style: const TextStyle(fontSize: 14, height: 1.3),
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
                  child: NexioButton(context.tr('继续'), onPressed: advance),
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
  Widget build(BuildContext context) => _SetupLayout(
    step: step,
    back: back,
    footer: footer,
    rows: [
      if (step == _Step.settings) const SizedBox(height: 4),
      Text(
        context.tr(
          step == _Step.terms
              ? '您需要同意《Nexio课程表隐私政策》才可继续使用本应用，我们将严格遵守相关法律法规和该政策以保护您的个人信息。'
              : '以下选项会作为应用的初始偏好，之后随时可以在设置里修改。',
        ),
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xff929292),
          fontSize: 14,
          height: 1.4,
        ),
      ),
      const SizedBox(height: 20),
      if (step == _Step.terms)
        NexioCard(
          children: [
            NexioTile(
              context.tr('《Nexio 课程表隐私政策》'),
              trailing: const NexioIcon(
                NexioSymbol.chevronForward,
                size: 20,
                color: Color(0xffc8c8c8),
              ),
              height: 60,
              onTap: () => context.push(const PrivacyPage()),
            ),
          ],
        )
      else
        const _InitialPreferences(),
    ],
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
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            const MaterialOption(),
            _option(
              context,
              '主界面风格',
              'mode',
              homeStyles,
              subtitle: '沉浸模式隐藏底部导航',
            ),
            _option(
              context,
              '默认首页',
              'tab',
              tabLabels,
              subtitle: '首次启动时默认显示的页面',
              initial: 1,
            ),
            ToggleTile(
              '预测性返回动画',
              m.prefs.flag('predictive', true),
              (v) => m.put('predictive', v),
              subtitle: '返回进度实时跟随手指的动画',
            ),
          ],
        ),
      ],
    );
  }

  Widget _option(
    BuildContext context,
    String name,
    String key,
    List<String> labels, {
    String? subtitle,
    int initial = 0,
  }) {
    final m = context.model;
    final index = m.prefs.integer(key, initial).clamp(0, labels.length - 1);
    return NexioTile(
      context.tr(name),
      subtitle: subtitle == null ? null : context.tr(subtitle),
      detail: context.tr(labels[index]),
      trailing: const NexioIcon(
        NexioSymbol.arrowUpDown,
        size: 19,
        color: Colors.grey,
      ),
      onTap: () async {
        final result = await choose(
          context,
          name,
          labels.asMap(),
          selected: index,
        );
        if (result != null) m.put(key, result);
      },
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
      : 55;
  double get firstCardTop => top + inset + title + (short ? 0 : 104);
  double get backTop =>
      short ? top + 6 : math.max(48, top + (language ? -14 : 7));
}

// These icons are self-contained JSON vectors. Keep the normal Lottie player
// and cache the parsed assets without linking its ZIP and image loaders.
class _SetupAnimation extends AssetLottie {
  _SetupAnimation(String name) : super('assets/lottie/$name.json');

  @override
  Future<LottieComposition> load({BuildContext? context}) {
    final assets = context == null
        ? rootBundle
        : DefaultAssetBundle.of(context);
    return assets.loadStructuredBinaryData(
      assetName,
      (data) => LottieComposition.parseJsonBytes(Uint8List.sublistView(data)),
    );
  }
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
                                    lottie: _SetupAnimation(asset),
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
                                        color: Color(0xff171717),
                                        fontSize: 32,
                                        height: 1.18,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (step == _Step.language && !metrics.short)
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
