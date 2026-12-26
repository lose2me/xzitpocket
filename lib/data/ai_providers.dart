import '../domain/values.dart';

/// Names and model IDs follow AiProviders.kt at the pinned upstream revision.
/// The list is local. A provider can change its catalog independently.
class AiProvider {
  const AiProvider(this.id, this.label, this.url, this.models);
  final String id, label, url;
  final List<String> models;

  static const free = AiProvider('free', '每日免费 AI', '', []);
  static const custom = AiProvider('custom', '自定义', '', []);
  static const presets = [
    free,
    AiProvider('deepseek', 'DeepSeek', 'https://api.deepseek.com', [
      'deepseek-flash',
      'deepseek-v4-pro',
    ]),
    AiProvider('mimo', 'MiMo', 'https://api.xiaomimimo.com/v1', [
      'mimo-v2.6-flash',
      'mimo-v2.6-pro',
    ]),
    AiProvider('glm', 'GLM', 'https://open.bigmodel.cn/api/paas/v4', [
      'glm-5.3',
      'glm-5.3-flash',
      'glm-5.3-flashx',
      'glm-5.2',
      'glm-4.7',
    ]),
    AiProvider('kimi', 'Kimi', 'https://api.moonshot.cn/v1', [
      'kimi-k3.1-pro',
      'kimi-k3.1-pro-highspeed',
      'kimi-k3',
    ]),
    AiProvider('minimax', 'MiniMax', 'https://api.minimax.cn/v1', [
      'MiniMax-M3.1-Flash',
      'MiniMax-M3',
    ]),
    AiProvider(
      'qwen',
      'Qwen',
      'https://dashscope.aliyuncs.com/compatible-mode/v1',
      ['qwen4-max', 'qwen3.8-max', 'qwen3.8-flash'],
    ),
    AiProvider('hunyuan', '混元', 'https://tokenhub.tencentmaas.com/v1', [
      'hy4',
      'hy4-flash',
      'hy4-preview',
    ]),
    AiProvider('seed', 'Seed', 'https://ark.cn-beijing.volces.com/api/v3', [
      'doubao-seed-2-1-pro-260915',
      'doubao-seed-evolving',
      'doubao-seed-2-1-turbo-260628',
      'doubao-seed-2-1-lite-260915',
    ]),
    AiProvider('gpt', 'GPT', 'https://api.openai.com/v1', [
      'gpt-6.1-sol',
      'gpt-6.1-terra',
      'gpt-6-astra',
      'gpt-6-luna',
    ]),
    AiProvider('claude', 'Claude', 'https://api.anthropic.com/v1', [
      'claude-opus-5-5',
      'claude-sonnet-5-5',
      'claude-fable-5-1',
      'claude-haiku-5-5',
    ]),
    AiProvider(
      'gemini',
      'Gemini',
      'https://generativelanguage.googleapis.com/v1beta/openai',
      ['gemini-3.8-flash', 'gemini-4-argon'],
    ),
    AiProvider('grok', 'Grok', 'https://api.x.ai/v1', [
      'grok-4.7',
      'grok-4.6',
      'grok-4.5',
    ]),
    custom,
  ];

  static AiProvider byId(String id) =>
      presets.where((p) => p.id == id).firstOrNull ?? free;
}

class AiSettings {
  const AiSettings({
    this.provider = AiProvider.free,
    this.url = '',
    this.model = '',
    this.key = '',
    this.customModel = false,
  });
  final AiProvider provider;
  final String url, model, key;
  final bool customModel;

  static const storageKey = 'ai.provider';
  factory AiSettings.read(Json data) {
    final preset = AiProvider.byId(data.str('provider'));
    if (preset == AiProvider.free) return const AiSettings();
    final address = preset == AiProvider.custom ? data.str('url') : preset.url;
    final name = data.str('model');
    return AiSettings(
      provider: preset,
      url: address,
      model: name,
      customModel: data.flag('customModel') || !preset.models.contains(name),
      key: address == data.str('url') ? data.str('key') : '',
    );
  }

  Json? record() => provider == AiProvider.free
      ? null
      : {
          'provider': provider.id,
          'url': url,
          'model': model,
          'customModel': customModel,
          'key': key,
        };
}
