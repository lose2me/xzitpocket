import '../data/ai.dart';
import '../data/network.dart';
import '../domain/reminders.dart';
import '../domain/schedule.dart';
import 'kit.dart';
import 'mcp.dart';
import 'operation.dart';
import 'transfer.dart';

const _providers = {
  '自定义': '',
  'DeepSeek': 'https://api.deepseek.com',
  'MiMo': 'https://api.xiaomimimo.com/v1',
  'GLM': 'https://open.bigmodel.cn/api/paas/v4',
  'Kimi': 'https://api.moonshot.cn/v1',
  'MiniMax': 'https://api.minimax.cn/v1',
  'Qwen': 'https://dashscope.aliyuncs.com/compatible-mode/v1',
  '混元': 'https://tokenhub.tencentmaas.com/v1',
  'Seed': 'https://ark.cn-beijing.volces.com/api/v3',
  'OpenAI': 'https://api.openai.com/v1',
  'Claude': 'https://api.anthropic.com/v1',
  'Gemini': 'https://generativelanguage.googleapis.com/v1beta/openai',
  'Grok': 'https://api.x.ai/v1',
};

class AiPage extends StatefulWidget {
  const AiPage({
    super.key,
    this.embedded = false,
    this.network = const Network(),
  });
  final bool embedded;
  final Network network;
  @override
  State<AiPage> createState() => _AiState();
}

class _AiState extends State<AiPage> with Operation {
  String provider = '自定义';
  final address = TextEditingController(),
      model = TextEditingController(),
      key = TextEditingController();
  bool tested = false;

  @override
  void dispose() {
    for (final field in [address, model, key]) {
      field.dispose();
    }
    super.dispose();
  }

  void edited(String value) {
    if (tested) setState(() => tested = false);
  }

  Future<void> changeProvider() async {
    final choice = await choose(context, '服务商', {
      for (final name in _providers.keys) name: name,
    }, selected: provider);
    if (choice == null || choice == provider || !mounted) return;
    setState(() {
      key.clear();
      model.clear();
      provider = choice;
      address.text = _providers[choice]!;
      tested = false;
    });
  }

  AiClient client() =>
      AiClient(address.text, model.text, key.text, network: widget.network);

  void test() => perform(() async {
    final service = client();
    final ok = await confirm(
      context,
      '测试连接',
      context.fmt('向 %s 发送测试消息 OK。此次请求会使用你填写的 API Key，服务商可能计费。', [
        service.endpoint.host,
      ]),
      ok: '测试',
    );
    if (!ok || !mounted) return;
    setState(() => tested = false);
    await service.test();
    if (mounted &&
        service.endpoint == client().endpoint &&
        service.model == model.text.trim()) {
      setState(() => tested = true);
    }
  });

  void shorten() => perform(() async {
    final m = context.read;
    final s = m.schedule;
    final names = <String, int>{};
    for (final item in s.allCourses) {
      for (final label in [(item.name, 2), (item.room, 1)]) {
        final name = label.$1;
        if (name.trim().isNotEmpty && !name.contains(RegExp(r'[\r\n=]'))) {
          names[name] = (names[name] ?? 0) | label.$2;
        }
      }
    }
    if (names.isEmpty) throw const FormatException('请先添加课程');
    final service = client();
    final selected = await context.push<Set<String>>(
      _LabelSelection(names.keys.toList(), service.endpoint.host),
    );
    if (!mounted || selected == null || selected.isEmpty) return;
    final result = await service.shorten(selected);
    if (!mounted || m.schedule != s) return;
    if (result.isEmpty) {
      context.toast('无需精简');
      return;
    }
    final accepted = await context.push<Set<String>>(
      _LabelSelection(
        result.keys.toList(),
        service.endpoint.host,
        result: result,
      ),
    );
    if (!mounted || accepted == null || accepted.isEmpty || m.schedule != s) {
      return;
    }
    final settings = m.reminderSettings;
    final aliases = ShortLabel.parseAbbreviations(settings.str('aiAliases'));
    int scope = settings.integer('scope');
    for (final name in accepted) {
      scope |= names[name]!;
      aliases[name] = result[name]!;
    }
    m.updateReminders({
      'scope': scope,
      'useAiAliases': true,
      'aiAliases': aliases.entries
          .map((item) => '${item.key}=${item.value}')
          .join('\n'),
    });
    context.toast('已保存通知简称');
  });

  @override
  Widget build(BuildContext context) => PageShell(
    'AI 功能',
    embedded: widget.embedded,
    children: [
      NexioCard(
        children: [
          NexioTile(
            context.tr('MCP 服务'),
            subtitle: context.tr('让本机 AI 助手查询或修改课表'),
            onTap: () => context.push(const McpPage()),
          ),
        ],
      ),
      NexioSection(context.tr('模型服务商')),
      NexioCard(
        children: [
          NexioTile(
            context.tr('服务商'),
            detail: context.tr(provider),
            onTap: changeProvider,
            enabled: !busy,
          ),
          AbsorbPointer(
            absorbing: busy,
            child: Column(
              children: [
                if (provider == '自定义')
                  EntryField(
                    '服务地址',
                    address,
                    hint: 'https://…/v1',
                    maxLength: 512,
                    keyboard: TextInputType.url,
                    onChanged: (v) {
                      key.clear();
                      edited(v);
                    },
                  )
                else
                  Note(address.text),
                EntryField(
                  '模型名称',
                  model,
                  hint: '模型 ID',
                  onChanged: edited,
                  maxLength: 160,
                ),
                EntryField(
                  'API Key',
                  key,
                  obscure: true,
                  maxLength: 1024,
                  hint: '必填',
                  onChanged: edited,
                ),
              ],
            ),
          ),
        ],
      ),
      const Note('使用兼容 Chat Completions 的 HTTPS 服务。密钥仅在本页使用，离开页面后清除。'),
      NexioCard(
        children: [
          NexioTile(
            context.tr(tested ? '连接成功' : '尚未测试'),
            trailing: FilledButton(
              onPressed: busy ? null : test,
              child: Text(context.tr('测试')),
            ),
          ),
        ],
      ),
      if (busy) const LinearProgressIndicator(),
      NexioSection(context.tr('功能入口')),
      NexioCard(
        children: [
          NexioTile(
            context.tr('通知精简缩略语'),
            subtitle: context.tr('选择课程名和地点，预览简称后应用'),
            enabled: !busy,
            onTap: shorten,
          ),
          NexioTile(
            context.tr('AI 文本导入'),
            subtitle: context.tr('粘贴由AI解析后的课程进行导入'),
            onTap: () async {
              final s = await context.push<Schedule>(const PastePage(ai: true));
              if (context.mounted && s != null) await reviewImport(context, s);
            },
          ),
        ],
      ),
    ],
  );
}

class _LabelSelection extends StatefulWidget {
  const _LabelSelection(this.names, this.host, {this.result});
  final List<String> names;
  final String host;
  final Map<String, String>? result;
  @override
  State<_LabelSelection> createState() => _SelectionState();
}

class _SelectionState extends State<_LabelSelection> {
  late final picked = widget.names.take(150).toSet();
  @override
  Widget build(BuildContext context) {
    final preview = widget.result != null;
    return PageShell(
      preview ? '预览简称' : '选择发送内容',
      bottom: NexioButton(
        '${context.tr(preview ? '应用' : '发送')} (${picked.length})',
        onPressed: picked.isEmpty ? null : () => Navigator.pop(context, picked),
      ),
      children: [
        Note(
          preview
              ? '仅应用勾选的简称，课表保留原文。可在课程提醒中编辑或删除简称。'
              : context.fmt('仅将勾选的名称发送至 %s。每次最多 150 条，服务商可能计费。', [widget.host]),
        ),
        NexioCard(
          children: [
            for (final name in widget.names)
              ToggleTile(
                name,
                picked.contains(name),
                (value) {
                  if (value && picked.length >= 150) {
                    context.toast('一次最多选择 150 条');
                    return;
                  }
                  setState(() {
                    if (value) {
                      picked.add(name);
                    } else {
                      picked.remove(name);
                    }
                  });
                },
                subtitle: widget.result?[name],
                literal: true,
              ),
          ],
        ),
      ],
    );
  }
}
