import 'dart:async';
import 'package:flutter/services.dart';
import '../data/mcp/catalog.dart';
import '../data/mcp/local.dart';
import '../data/mcp/session.dart';
import 'kit.dart';
import 'operation.dart';

class McpPage extends StatefulWidget {
  const McpPage({super.key});
  @override
  State<McpPage> createState() => _McpState();
}

class _McpState extends State<McpPage> with Operation {
  bool write = false, details = false;
  LocalMcp? server;
  @override
  void dispose() {
    unawaited(server?.stop());
    super.dispose();
  }

  Future<bool> approve(String summary) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    return confirm(context, '允许修改当前课表？', summary, ok: '允许');
  }

  void toggle(bool enabled) => perform(() async {
    if (!enabled) {
      await server?.stop();
      if (mounted) setState(() => server = null);
      return;
    }
    final session = McpSession(
      context.read,
      privateDetails: details,
      approve: write ? approve : null,
    );
    final local = await LocalMcp.start(session);
    if (!mounted) {
      await local.stop();
      return;
    }
    setState(() => server = local);
  });

  Future<void> copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) context.toast('已复制到剪贴板');
  }

  @override
  Widget build(BuildContext context) {
    final local = server;
    final inactive = local == null && !busy;
    return PageShell(
      'MCP 服务',
      children: [
        NexioCard(
          children: [
            ToggleTile(
              '本地 MCP 服务',
              local != null,
              toggle,
              enabled: !busy,
              subtitle: context.model.schedule.name,
              literalSubtitle: true,
            ),
          ],
        ),
        const Note('仅允许本机持有访问令牌的客户端连接。退出此页即关闭，重新启动会更换令牌。'),
        NexioSection(context.tr('访问范围')),
        NexioCard(
          children: [
            ToggleTile(
              '开放教师和备注',
              details,
              (v) => setState(() => details = v),
              enabled: inactive,
            ),
            ToggleTile(
              '允许修改课表',
              write,
              (v) => setState(() => write = v),
              enabled: inactive,
            ),
          ],
        ),
        const Note('默认可读取当前课表的课程名、地点、上课时间和作息。日程与考试不对外开放。每次修改都要在这里确认。'),
        if (local != null) ...[
          NexioSection(context.tr('连接信息')),
          NexioCard(
            children: [
              NexioTile(
                context.tr('复制服务地址'),
                subtitle: local.endpoint.toString(),
                onTap: () => copy(local.endpoint.toString()),
                trailing: const NexioIcon(NexioSymbol.copy),
              ),
              NexioTile(
                context.tr('复制访问令牌'),
                subtitle: 'Authorization Bearer',
                onTap: () => copy(local.token),
                trailing: const NexioIcon(NexioSymbol.copy),
              ),
            ],
          ),
          const Note('请只将令牌粘贴到可信任的本机客户端。连接方式为 Streamable HTTP。'),
        ],
        NexioSection(context.tr('可用工具')),
        NexioCard(
          children: [
            for (final t in tools)
              if (!t.write || write)
                NexioTile(t.name, subtitle: context.tr(t.description)),
          ],
        ),
      ],
    );
  }
}
