import 'dart:async';
import '../../data/import_target.dart';
import '../../data/mcp/cloud.dart';
import '../../data/network.dart';
import '../../platform/secrets.dart';
import '../connection_card.dart';
import '../kit.dart';
import '../operation.dart';

enum _Action { test, preview, confirm }

class CloudMcpSection extends StatefulWidget {
  const CloudMcpSection({super.key, this.store, this.network});
  final SecretStore? store;
  final Network? network;

  @override
  State<CloudMcpSection> createState() => _CloudMcpSectionState();
}

class _CloudMcpSectionState extends State<CloudMcpSection>
    with AutomaticKeepAliveClientMixin {
  // Scrolling down to the tools must not discard a pending confirmation.
  @override
  bool get wantKeepAlive => true;
  final address = TextEditingController(), token = TextEditingController();
  final scope = NetworkScope();
  late final store =
      widget.store ?? (context.read.persistent ? context.read.secrets : null);
  Timer? saveTimer;
  bool loading = false, enabled = false, saveFailed = false;
  _Action? task;
  CloudStatus? status;
  String? error;
  ({CloudPreview preview, ImportTarget source, String name})? pending;

  CloudMcpConfig get config => CloudMcpConfig(
    enabled: enabled,
    address: address.text.trim(),
    token: token.text.trim(),
  );

  @override
  void initState() {
    super.initState();
    if (store != null) load();
  }

  Future<void> load() async {
    loading = true;
    try {
      final saved = CloudMcpConfig.read(
        await store!.read(CloudMcpConfig.storageKey),
      );
      if (!mounted) return;
      enabled = saved.enabled;
      address.text = saved.address;
      token.text = saved.token;
    } on Exception {
      saveFailed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  void edit({bool server = false}) {
    if (server) token.clear();
    setState(() {
      status = null;
      pending = null;
      error = null;
    });
    saveTimer?.cancel();
    if (store != null) {
      saveTimer = Timer(const Duration(milliseconds: 500), save);
    }
  }

  Future<void> save() async {
    try {
      await store!.write(CloudMcpConfig.storageKey, config.record());
      if (mounted && saveFailed) setState(() => saveFailed = false);
    } on Exception {
      if (mounted) setState(() => saveFailed = true);
    }
  }

  @override
  void dispose() {
    if (saveTimer?.isActive ?? false) {
      saveTimer!.cancel();
      unawaited(save());
    }
    scope.close();
    address.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> run(_Action action) async {
    if (task != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final schedule = context.read.schedule;
    final current = pending;
    setState(() {
      task = action;
      pending = null;
      error = null;
      status = null;
    });
    try {
      if (action == _Action.confirm) {
        if (current == null ||
            current.source.schedule != schedule ||
            current.name != schedule.name ||
            !current.source.unchanged) {
          throw const FormatException('课表已变化，请重新生成预览');
        }
        status = await current.preview.confirm();
      } else {
        final cloud = CloudMcp(
          config,
          network: widget.network ?? Network(scope: scope),
        );
        if (action == _Action.test) {
          status = await cloud.inspect();
        } else {
          final source = ImportTarget(schedule);
          final name = schedule.name;
          final preview = await cloud.preview(schedule);
          if (!mounted) return;
          pending = (preview: preview, source: source, name: name);
        }
      }
    } on Exception catch (e) {
      error = messageFor(e);
    } finally {
      if (mounted) setState(() => task = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final editable = !loading && task == null;
    final active = enabled && editable && address.text.trim().isNotEmpty;
    final state = status;
    final preview = pending?.preview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexioSection(context.tr('云端 MCP'), top: 19),
        NexioCard(
          children: [
            ToggleTile(
              '启用云端连接',
              enabled,
              (value) {
                enabled = value;
                edit();
              },
              subtitle: '允许本机访问已配置的服务器',
              enabled: editable,
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            AbsorbPointer(
              absorbing: !editable,
              child: Column(
                children: [
                  EntryField(
                    '云端地址',
                    address,
                    hint: 'https://…/mcp',
                    maxLength: 2048,
                    keyboard: TextInputType.url,
                    onChanged: (_) => edit(server: true),
                  ),
                  EntryField(
                    '云端 Token',
                    token,
                    hint: '留空则不校验',
                    obscure: true,
                    maxLength: 4096,
                    onChanged: (_) => edit(),
                  ),
                ],
              ),
            ),
            NexioTile(
              context.tr('上传当前课表'),
              subtitle: context.tr('上传当前课表到云端服务器，预览确认后替换云端文件'),
              verticalPadding: 14,
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: ServiceAction(
                  task == null ? '上传' : '处理中…',
                  onTap: active && preview == null
                      ? () => run(_Action.preview)
                      : null,
                ),
              ),
            ),
            resizeContent(
              context,
              alignment: Alignment.topCenter,
              child: preview == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.fmt('将上传 %d 条排课记录%s，基于云端版本 %d。确认后才会保存。', [
                              preview.count,
                              preview.before.hasSchedule
                                  ? context.tr('并替换当前云端课表')
                                  : '',
                              preview.before.revision,
                            ]),
                            style: const TextStyle(fontSize: 14),
                          ),
                          gap,
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ServiceAction(
                                '取消',
                                primary: false,
                                onTap: () => setState(() => pending = null),
                              ),
                              ServiceAction(
                                '确认上传',
                                onTap: () => run(_Action.confirm),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
        gap,
        ConnectionCard(
          testing: task == _Action.test,
          result: error != null
              ? (ok: false, text: context.tr(error!))
              : state == null
              ? null
              : (
                  ok: true,
                  text: context.fmt('连接正常 云端版本 %d %s', [
                    state.revision,
                    context.tr(state.hasSchedule ? '已有课表' : '云端为空'),
                  ]),
                ),
          onTap: active ? () => run(_Action.test) : null,
        ),
        if (saveFailed) const Note('无法安全保存连接配置，请解锁设备后重试'),
      ],
    );
  }
}
