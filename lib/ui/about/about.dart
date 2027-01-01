import 'package:flutter/services.dart';
import '../../platform/device.dart';
import '../card_overlay.dart';
import '../kit.dart';
import '../onboarding.dart';
import 'backdrop.dart';
import 'diagnostic_card.dart';

Future<void> _visit(BuildContext context, String url) async {
  if (!await context.read.device.openLink(Uri.parse(url)) && context.mounted) {
    context.toast('无法打开链接');
  }
}

class AboutPage extends StatefulWidget {
  const AboutPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<AboutPage> createState() => _AboutState();
}

class _AboutState extends State<AboutPage> {
  final scroll = ScrollController();
  bool title = false;
  late final identity = context.read.session.active
      ? context.read.session.profile()
      : Future<Json>.value({});
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      final visible = scroll.offset > 170;
      if (visible != title) setState(() => title = visible);
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> revokeConsent() async {
    final exit = Device.android;
    if (!await confirm(
          context,
          '撤回隐私政策同意',
          exit
              ? '撤回后将关闭应用，且需要重新同意隐私政策才能继续使用。确定撤回吗？'
              : '撤回后需重新同意隐私政策才能继续使用，课表将保留在本机。确定撤回吗？',
          ok: exit ? '撤回并退出' : '撤回同意',
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    final model = context.read;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await model.revoke();
    if (exit && model.saveError == null) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final glass = context.glass != GlassMaterial.solid;
    // The background is already diffuse. Let its hue show through without
    // resampling the full moving layer once for each card.
    final surface = !glass
        ? context.card
        : context.dark
        ? const Color(0x1ac2caff)
        : const Color(0xaaffffff);
    final label = context.tr('关于应用');
    return PageShell(
      title ? label : '',
      literalTitle: true,
      large: false,
      embedded: widget.embedded,
      scrollController: scroll,
      contentTop: 0,
      background: AboutBackdrop(scroll: scroll, identity: identity),
      children: [
        SizedBox(height: widget.embedded ? 336 : 368),
        NexioCard(
          radius: 20,
          color: surface,
          children: [
            OptionTile<int>(
              '应用语言',
              model.prefs
                  .integer('language', -1)
                  .clamp(-1, languages.length - 1),
              {-1: context.tr('跟随系统'), ...languages.asMap()},
              model.selectLanguage,
              literalOptions: true,
            ),
            NexioTile(context.tr('项目仓库'), onTap: () => _repos(context)),
            NexioTile(
              context.tr('开源协议'),
              detail: 'AGPL-3.0',
              onTap: () => context.push(const _LicensePage()),
            ),
            LayoutBuilder(
              builder: (c, box) => NexioTile(
                context.tr('隐私政策'),
                onTap: () => context.push(const PrivacyPage()),
                chevron: true,
                trailing: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .40),
                  child: NexioPress(
                    onTap: revokeConsent,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(
                        context.tr('撤回同意'),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 14.5,
                          color: Color(0xfff44336),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        gap,
        _Thanks(surface),
        gap,
        DiagnosticCard(model.diagnostics, color: surface, identity: identity),
        const SizedBox(height: 28),
        Text(
          context.tr('© 2026 Nexio课程表 ').trim(),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: context.actionColor),
        ),
        const SizedBox(height: 6),
        Text(
          'XZIT Pocket Flutter',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: context.actionColor),
        ),
        const SizedBox(height: 163),
      ],
    );
  }
}

void _repos(BuildContext c) {
  showCardOverlay<void>(c, (context) {
    Widget link(String name, String icon, String url) => Flexible(
      child: NexioPress(
        onTap: () => _visit(context, url),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child: Column(
            children: [
              Image.asset(
                'assets/images/$icon',
                width: 48,
                height: 48,
                color: name == 'GitHub' ? context.ink : null,
              ),
              smallGap,
              Text(name, style: TextStyle(color: context.ink, fontSize: 14)),
            ],
          ),
        ),
      ),
    );
    return DialogPanel(
      title: context.tr('项目仓库'),
      children: [
        smallGap,
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            link(
              'GitHub',
              'github.webp',
              'https://github.com/lose2me/xzitpocket/tree/v3',
            ),
            link(
              'Gitee',
              'gitee.png',
              'https://gitee.com/com_haooz_account/hyper_schedule',
            ),
          ],
        ),
        const SizedBox(height: 20),
        NexioButton(
          context.tr('完成'),
          flat: true,
          primary: false,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }, nested: true);
}

class _Thanks extends StatefulWidget {
  const _Thanks(this.color);
  final Color color;
  @override
  State<_Thanks> createState() => _ThanksState();
}

class _ThanksState extends State<_Thanks> {
  bool expanded = true;
  static const credits = [
    ('Miuix', 'Yukonga', 'compose-miuix-ui/miuix'),
    ('OkHttp', 'Square', 'square/okhttp'),
    ('warehouse', 'XingHeYuZhuan', 'XingHeYuZhuan/shiguang_warehouse'),
    ('Shizuku', 'RikkaApps', 'RikkaApps/Shizuku'),
    ('SoftGlass', 'HaoZai000', 'HaoZai000/softglass'),
  ];

  @override
  Widget build(BuildContext context) {
    final title = context.tr('特别致谢');
    return NexioPreferenceFocus.mark(
      context,
      title,
      NexioCard(
        radius: 20,
        color: widget.color,
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 11),
        children: [
          Semantics(
            expanded: expanded,
            child: NexioPress(
              onTap: () => setState(() => expanded = !expanded),
              child: Padding(
                padding: const EdgeInsets.only(top: 20, bottom: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: heading.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? .25 : -.25,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      child: NexioIcon(
                        NexioSymbol.chevronForward,
                        color: context.actionColor,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          NexioCardExpand(
            visible: expanded,
            builder: (c) => Column(
              children: [
                for (final (project, person, path) in credits)
                  NexioPress(
                    onTap: () => _visit(c, 'https://github.com/$path'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              project,
                              style: TextStyle(
                                color: c.accent,
                                fontSize: 15,
                                height: 1.2,
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              person,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: c.actionColor,
                                fontSize: 15,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LicensePage extends StatelessWidget {
  const _LicensePage();
  @override
  Widget build(BuildContext context) => PageShell(
    '开源协议',
    children: [
      NexioCard(
        children: [
          NexioTile(
            'NexioSchedule',
            subtitle: 'HaoZai000 Kotlin Compose Multiplatform',
            onTap: () => _visit(
              context,
              'https://github.com/HaoZai000/NexioSchedule/commit/e0733a6afa31aa98d150004ff18679a152f499dd',
            ),
          ),
          NexioTile(
            'Nexio UI, Miuix, Soft Glass',
            subtitle: 'lose2me Flutter',
            onTap: () =>
                _visit(context, 'https://github.com/lose2me/nexio-flutter'),
          ),
          NexioTile(
            context.tr('第三方开源许可'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Nexio Schedule',
            ),
          ),
        ],
      ),
      gap,
      FutureBuilder<String>(
        future: rootBundle.loadString('LICENSE'),
        builder: (c, s) {
          if (s.hasError) return Text(c.tr('加载失败'));
          if (!s.hasData) return const SizedBox.shrink();
          return SelectableText(
            s.data!,
            style: TextStyle(fontSize: 14, color: c.ink),
          );
        },
      ),
    ],
  );
}
