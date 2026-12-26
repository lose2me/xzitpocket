import '../../data/mcp/catalog.dart';
import '../kit.dart';

const _steps = [
  '打开设置 → 小米澎湃 AI → 超级小爱 → MCP 服务 → 开启MCP 服务',
  '点右上角「+」，名称随意填写',
  '服务器地址填写上方地址，Token 请填入本机设置或生成的令牌',
  '保存后对「专家」小爱提问需求即可',
];

List<Widget> mcpGuide(BuildContext context) {
  final secondary = TextStyle(
    fontSize: 13,
    height: 1.45,
    color: context.summaryColor,
  );
  return [
    NexioSection(context.tr('在超级小爱中接入'), top: 19),
    NexioCard(
      children: [
        for (final (i, step) in _steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '${i + 1}.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: context.accent,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    context.tr(step),
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
    NexioSection(context.tr('提供的能力'), top: 19),
    NexioCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            context.tr('查询直接返回；新增、修改、删除、调课、停课、放假等写操作会先给出摘要，确认后才生效，且可撤销'),
            style: secondary,
          ),
        ),
        for (final tool in tools) ...[
          if (tool != tools.first)
            Divider(
              height: 1,
              thickness: .5,
              color: context.ink.withValues(alpha: .08),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            child: Text(
              tool.name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(context.tr(tool.description), style: secondary),
          ),
        ],
      ],
    ),
  ];
}
