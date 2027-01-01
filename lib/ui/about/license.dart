import 'package:flutter/services.dart';
import '../kit.dart';
import 'policy.dart';

// Split at the headings in the bundled AGPL text. Preserve the notice,
// preamble, all numbered clauses and the application guide in source order.
List<(String, String)> licenseSections(String source) {
  final parts = source.split(
    RegExp(
      r'(?=^  [1-9]\d*\. |^ +Preamble$|^ +TERMS AND CONDITIONS$|^ +How to Apply These Terms to Your New Programs$)',
      multiLine: true,
    ),
  );
  (String, String) section(String part) {
    final lineBreak = part.indexOf('\n');
    final title = part.substring(0, lineBreak).trim();
    final text = part.substring(lineBreak).trim();
    // Wrap prose to the reading width. Preserve the layout of the sample
    // notices at the end of the license.
    final paragraphs = text.split('\n\n');
    return (
      title,
      paragraphs
          .map((p) {
            if (title.startsWith('How to Apply') && p.startsWith('    ')) {
              return p.replaceAll(RegExp(r'^    ', multiLine: true), '');
            }
            return p.trim().replaceAll(RegExp(r'\n *'), ' ');
          })
          .join('\n\n'),
    );
  }

  return [
    ('二、版权声明', parts.first.trim()),
    for (final part in parts.skip(1)) section(part),
  ];
}

class OpenSourcePage extends StatefulWidget {
  const OpenSourcePage({super.key});

  @override
  State<OpenSourcePage> createState() => _OpenSourcePageState();
}

class _OpenSourcePageState extends State<OpenSourcePage> {
  late final sections = rootBundle.loadString('LICENSE').then(licenseSections);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<(String, String)>>(
    future: sections,
    builder: (context, snapshot) => PageShell(
      '开源协议',
      contentBottom: 60,
      children: [
        PolicyHeader(
          'Nexio 课程表 开源协议',
          context.tr(
            'GNU Affero General Public License v3.0（AGPL-3.0）\n本页提供协议原文和第三方开源许可。',
          ),
        ),
        PolicySection(
          '一、开源协议摘要',
          children: [
            Text(
              context.tr(
                '本应用采用 GNU Affero General Public License v3.0（AGPL-3.0）。Flutter 版移植自 NexioSchedule 的 Android 版，界面使用 Nexio UI、Miuix 和 Soft Glass 的 Flutter 移植组件。',
              ),
            ),
            const PolicyNote('下方可查看移植所依据的上游版本和组件仓库。第三方依赖的版权声明和许可单独列出。'),
          ],
        ),
        NexioCard(
          children: [
            NexioTile(
              'NexioSchedule',
              subtitle: 'HaoZai000 Kotlin Compose Multiplatform',
              onTap: () => context.openLink(
                'https://github.com/HaoZai000/NexioSchedule/commit/e0733a6afa31aa98d150004ff18679a152f499dd',
              ),
            ),
            NexioTile(
              'Nexio UI, Miuix, Soft Glass',
              subtitle: 'lose2me Flutter',
              onTap: () =>
                  context.openLink('https://github.com/lose2me/nexio-flutter'),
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
        if (snapshot.hasError) Text(context.tr('加载失败')),
        for (final (title, body) in snapshot.data ?? const <(String, String)>[])
          PolicySection(
            switch (title) {
              'Preamble' => '三、前言 Preamble',
              'TERMS AND CONDITIONS' => '四、条款正文 Terms and Conditions',
              'How to Apply These Terms to Your New Programs' =>
                '五、如何将本协议应用到您的新程序',
              _ => title,
            },
            children: [SelectableText(body)],
          ),
      ],
    ),
  );
}
