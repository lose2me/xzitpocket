import 'dart:async';

import 'package:flutter/services.dart';
import '../data/ai.dart';
import '../data/ai_providers.dart';
import '../data/network.dart';
import '../data/nexio_ai.dart';
import '../domain/schedule.dart';
import '../platform/ai_envelope.dart';
import '../platform/secrets.dart';
import 'kit.dart';
import 'mcp.dart';
import 'operation.dart';
import 'reminders.dart';
import 'transfer.dart';

part 'ai/cards.dart';

class AiPage extends StatefulWidget {
  const AiPage({
    super.key,
    this.embedded = false,
    this.network,
    this.free,
    this.store,
  });
  final bool embedded;
  final Network? network;
  final NexioAi? free;
  final SecretStore? store;
  @override
  State<AiPage> createState() => _AiState();
}

class _AiState extends State<AiPage> {
  final address = TextEditingController(),
      model = TextEditingController(),
      key = TextEditingController();
  final _scope = NetworkScope();
  late final AppModel app = context.read;
  late final store = widget.store ?? (app.persistent ? app.secrets : null);
  late final free = widget.free ?? NexioAi(app.session, AiEnvelope(app.device));
  AiProvider provider = AiProvider.free;
  bool customModel = false;
  bool restoring = false, savingFailed = false;
  Timer? _saveTimer;
  bool loading = false, testing = false;
  AiCapabilities? capabilities;
  String? failure;
  ({bool ok, String text})? result;

  @override
  void initState() {
    super.initState();
    if (store != null) restore();
    refresh();
  }

  Future<void> restore() async {
    restoring = true;
    try {
      final config = AiSettings.read(await store!.read(AiSettings.storageKey));
      if (!mounted) return;
      provider = config.provider;
      address.text = config.url;
      model.text = config.model;
      key.text = config.key;
      customModel = config.customModel;
    } on Exception {
      savingFailed = true;
    }
    if (mounted) setState(() => restoring = false);
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      save();
    }
    _scope.close();
    for (final field in [address, model, key]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (store == null) return;
    final config = AiSettings(
      provider: provider,
      url: address.text.trim(),
      model: model.text.trim(),
      key: key.text.trim(),
      customModel: customModel,
    );
    try {
      await store!.write(AiSettings.storageKey, config.record());
      if (mounted && savingFailed) setState(() => savingFailed = false);
    } on Exception {
      if (mounted) setState(() => savingFailed = true);
    }
  }

  void edited(String _) {
    if (result != null) setState(() => result = null);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 240), save);
  }

  void changeProvider(AiProvider next) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      key.clear();
      provider = next;
      address.text = next.url;
      model.text = next.models.firstOrNull ?? '';
      customModel = next == AiProvider.custom;
      result = null;
    });
    // Only this public preset ID is used to filter settings search results.
    app.put('aiProvider', next.id);
    _saveTimer?.cancel();
    save();
  }

  void changeModel(String name) {
    setState(() {
      customModel = name.isEmpty;
      if (!customModel) model.text = name;
      result = null;
    });
    _saveTimer?.cancel();
    save();
  }

  Future<void> refresh() async {
    if (loading) return;
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final info = await free.capabilities();
      if (mounted) capabilities = info;
    } on Exception catch (error) {
      if (mounted) {
        capabilities = null;
        failure = messageFor(error);
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> test() async {
    if (testing) return;
    if (app.prefs.flag('haptic', true)) HapticFeedback.selectionClick();
    setState(() {
      testing = true;
      result = null;
    });
    try {
      if (provider == AiProvider.free) {
        await refresh();
        if (!mounted) return;
        if (failure != null || capabilities?.enabled != true) {
          throw FormatException(failure ?? 'Nexio 免费 AI 暂未启用');
        }
        result = (ok: true, text: context.tr('Nexio 免费 AI 可用'));
      } else {
        final service = AiClient(
          address.text,
          model.text,
          key.text,
          network: widget.network ?? Network(scope: _scope),
        );
        if (!await confirm(
              context,
              '测试连接',
              context.fmt('向 %s 发送测试消息 OK。此次请求会使用你填写的 API Key，服务商可能计费。', [
                service.endpoint.host,
              ]),
              ok: '测试',
            ) ||
            !mounted) {
          return;
        }
        final timer = Stopwatch()..start();
        await service.test();
        if (mounted) {
          result = (
            ok: true,
            text: context.fmt('连接正常，耗时 %d ms', [timer.elapsedMilliseconds]),
          );
        }
      }
    } on Exception catch (error) {
      if (mounted) {
        result = (
          ok: false,
          text: context.fmt('连接失败：%s', [context.tr(messageFor(error))]),
        );
      }
    } finally {
      if (mounted) setState(() => testing = false);
    }
  }

  Future<void> openReminders() async {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      await save();
    }
    if (!mounted || savingFailed) return;
    await context.push(
      NexioPreferenceFocus(
        title: context.tr('通知外观'),
        request: 1,
        child: const RemindersPage(),
      ),
    );
    if (mounted && provider == AiProvider.free) refresh();
  }

  @override
  Widget build(BuildContext context) {
    final active = !restoring && !testing;
    final isFree = provider == AiProvider.free;
    return PageShell(
      'AI 功能',
      embedded: widget.embedded,
      contentTop: widget.embedded ? 0 : 10,
      children: [
        NexioCard(
          children: [
            NexioTile(
              context.tr('MCP 服务'),
              subtitle: context.tr('让 AI 助手直接查询或修改Nexio课程表'),
              height: 52,
              verticalPadding: 14,
              onTap: () => context.push(const McpPage()),
            ),
          ],
        ),
        NexioSection(context.tr('免费额度')),
        NexioPreferenceFocus.mark(
          context,
          context.tr('免费额度'),
          _QuotaCard(
            info: capabilities,
            loading: loading,
            error: failure,
            retry: refresh,
          ),
        ),
        NexioSection(context.tr('模型服务商')),
        NexioCard(
          children: [
            OptionTile(
              '服务商',
              provider,
              {for (final p in AiProvider.presets) p: p.label},
              active ? changeProvider : null,
              maxHeight: 420,
            ),
            Divider(
              height: 1,
              thickness: .5,
              indent: 16,
              endIndent: 16,
              color: context.ink.withValues(alpha: .08),
            ),
            NexioCardExpand(
              visible: isFree,
              alignment: AlignmentDirectional.topStart,
              builder: (c) => Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Text(
                  c.fmt('当前使用 Nexio 免费额度，模型：%s', [capabilities?.model ?? '']),
                  style: TextStyle(fontSize: 14, color: c.summaryColor),
                ),
              ),
            ),
            NexioCardExpand(
              visible: !isFree,
              builder: (c) => AbsorbPointer(
                absorbing: !active,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    NexioCardExpand(
                      visible: provider == AiProvider.custom,
                      builder: (_) => EntryField(
                        '接口地址',
                        address,
                        hint: 'https://…/v1',
                        maxLength: 512,
                        keyboard: TextInputType.url,
                        onChanged: (v) {
                          key.clear();
                          edited(v);
                        },
                      ),
                    ),
                    NexioCardExpand(
                      visible: provider.models.isNotEmpty,
                      builder: (_) => OptionTile<String>(
                        '模型名',
                        customModel ? '' : model.text,
                        {
                          for (final name in provider.models) name: name,
                          '': '自定义模型',
                        },
                        changeModel,
                        maxHeight: 360,
                      ),
                    ),
                    NexioCardExpand(
                      visible: customModel,
                      builder: (_) => EntryField(
                        '模型名',
                        model,
                        hint: '模型 ID',
                        onChanged: edited,
                        maxLength: 160,
                      ),
                    ),
                    EntryField(
                      'API key',
                      key,
                      obscure: true,
                      maxLength: 1024,
                      hint: 'sk-...',
                      onChanged: edited,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Text(
                        c.tr('API key 仅保存在本机，只发送给所选服务商'),
                        style: TextStyle(fontSize: 14, color: c.summaryColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (savingFailed) const Note('无法安全读写模型配置，请检查设备解锁状态后重试'),
        gap,
        NexioPreferenceFocus.mark(
          context,
          context.tr('测试'),
          _ConnectionCard(
            result: result,
            testing: testing,
            onTap: active && !(isFree && loading) ? test : null,
          ),
        ),
        NexioSection(context.tr('功能入口')),
        NexioCard(
          children: [
            NexioTile(
              context.tr('通知精简缩略语'),
              subtitle: context.tr('AI 自动压缩课程名与上课地点'),
              height: 52,
              verticalPadding: 14,
              enabled: active && !savingFailed,
              onTap: openReminders,
            ),
            NexioTile(
              context.tr('AI 文本导入'),
              subtitle: context.tr('用提示词把课表文本整理成导入格式'),
              height: 52,
              verticalPadding: 14,
              onTap: () async {
                final s = await context.push<Schedule>(
                  const PastePage(ai: true),
                );
                if (context.mounted && s != null) {
                  await reviewImport(context, s);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 108),
      ],
    );
  }
}
