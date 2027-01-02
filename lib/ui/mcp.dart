import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import '../data/mcp/host.dart';
import '../data/mcp/local.dart';
import '../platform/device.dart';
import 'connection_card.dart';
import 'kit.dart';
import 'mcp/cloud.dart';
import 'mcp/guide.dart';
import 'operation.dart';

class McpPage extends StatefulWidget {
  const McpPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<McpPage> createState() => _McpState();
}

class _McpState extends State<McpPage> with Operation {
  final token = TextEditingController();
  late final host = context.read.mcp;
  bool write = false, details = false, copied = false, saveFailed = false;
  Timer? resetCopy, saveTimer;

  @override
  void initState() {
    super.initState();
    host.approve = approve;
    if (context.read.persistent) load();
  }

  Future<void> load() async {
    busy = true;
    try {
      await host.ready;
      final access = await host.read();
      if (!mounted) return;
      details = access.details;
      write = access.write;
      token.text = access.token;
    } on Exception {
      saveFailed = true;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  void dispose() {
    host.approve = null;
    resetCopy?.cancel();
    if (saveTimer?.isActive ?? false) {
      saveTimer!.cancel();
      unawaited(save());
    }
    token.dispose();
    super.dispose();
  }

  LocalAccess get access =>
      LocalAccess(token: token.text.trim(), details: details, write: write);

  void edit() {
    saveTimer?.cancel();
    saveTimer = Timer(const Duration(milliseconds: 500), save);
  }

  Future<void> save() async {
    try {
      await host.save(access);
      if (mounted && saveFailed) setState(() => saveFailed = false);
    } on Exception {
      if (mounted) setState(() => saveFailed = true);
    }
  }

  Future<bool> approve(String summary) async {
    if (!mounted ||
        ModalRoute.isCurrentOf(context) != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    return confirm(context, '允许修改当前课表？', summary, ok: '允许');
  }

  void toggle(bool enabled) => perform(() async {
    FocusManager.instance.primaryFocus?.unfocus();
    saveTimer?.cancel();
    if (!enabled) {
      await host.disable();
      return;
    }
    try {
      await host.enable(access);
    } on SocketException {
      throw const FormatException('无法启动本地 MCP 服务');
    }
    if (mounted && host.server != null) {
      saveFailed = false;
      token.text = host.server!.token;
    }
  });

  Future<void> copyAddress() async {
    await Clipboard.setData(const ClipboardData(text: LocalMcp.address));
    if (!mounted) return;
    setState(() => copied = true);
    resetCopy?.cancel();
    resetCopy = Timer(
      const Duration(milliseconds: 1500),
      () => setState(() => copied = false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = host.server;
    final editable = service == null && !busy;
    return PageShell(
      'MCP 服务',
      embedded: widget.embedded,
      contentBottom: 60,
      children: [
        NexioSection(context.tr('本地 MCP'), top: 7),
        NexioCard(
          children: [
            ToggleTile(
              '开启 MCP 服务',
              service != null,
              toggle,
              enabled: !busy,
              subtitle: service != null
                  ? '运行中，可在 AI 助手中添加'
                  : Device.android
                  ? '关闭时不会启动服务与常驻通知'
                  : '仅供本机助手连接',
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            NexioTile(
              context.tr('服务器地址'),
              subtitle: LocalMcp.address,
              verticalPadding: 14,
              height: 51,
              trailing: ServiceAction(
                copied ? '已复制' : '复制',
                primary: false,
                onTap: copyAddress,
              ),
            ),
            if (service == null)
              AbsorbPointer(
                absorbing: !editable,
                child: EntryField(
                  'Token',
                  token,
                  hint: '留空自动生成',
                  obscure: true,
                  maxLength: 256,
                  onChanged: (_) => edit(),
                ),
              )
            else
              NexioTile(
                context.tr('复制访问令牌'),
                trailing: const NexioIcon(NexioSymbol.copy),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: service.token));
                  if (context.mounted) context.toast('已复制到剪贴板');
                },
              ),
          ],
        ),
        if (saveFailed) const Note('无法安全保存连接配置，请解锁设备后重试'),
        const CloudMcpSection(),
        ...mcpGuide(context),
        NexioSection(context.tr('访问范围')),
        NexioCard(
          children: [
            ToggleTile('开放教师和备注', details, (v) {
              setState(() => details = v);
              edit();
            }, enabled: editable),
            ToggleTile('允许修改课表', write, (v) {
              setState(() => write = v);
              edit();
            }, enabled: editable),
          ],
        ),
        const Note('默认可读取当前课表的课程名、地点、上课时间和作息。日程与考试不对外开放。每次修改都要在这里确认。'),
      ],
    );
  }
}
