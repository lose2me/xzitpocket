part of '../ai.dart';

class _QuotaCard extends StatelessWidget {
  const _QuotaCard({
    required this.info,
    required this.loading,
    required this.error,
    required this.retry,
  });
  final AiCapabilities? info;
  final bool loading;
  final String? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 14,
      height: 1.35,
      color: context.summaryColor,
    );
    final quota = info?.enabled == true ? info?.quota : null;
    return NexioCard(
      padding: const EdgeInsets.all(16),
      children: [
        if (loading)
          Text(context.tr('正在读取额度…'), style: style)
        else if (quota != null) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(context.tr('通知精简'), style: heading),
              Text(
                context.fmt('剩余 %d 次', [
                  (quota.limit - quota.used).clamp(0, quota.limit),
                ]),
                style: style.copyWith(
                  fontWeight: FontWeight.w500,
                  color: context.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          NexioProgressBar(
            progress: quota.limit > 0
                ? (quota.used / quota.limit).clamp(0, 1)
                : 0,
            foreground: context.actionColor,
          ),
          const SizedBox(height: 6),
          Text(
            context.fmt('今天已用 %d / %d 次', [quota.used, quota.limit]),
            style: style,
          ),
        ] else ...[
          Text(
            context.tr(
              info?.enabled == false ? 'Nexio 免费 AI 暂未启用' : '暂时拿不到额度信息',
            ),
            style: style.copyWith(color: context.ink),
          ),
          if (error != null && error != '暂时拿不到额度信息') ...[
            const SizedBox(height: 4),
            Text(context.tr(error!), style: style),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: IntrinsicWidth(
              child: NexioButton(
                context.tr('重试'),
                flat: true,
                primary: false,
                onPressed: retry,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(context.tr('每天 0 点重置；使用其它服务商不用免费额度'), style: style),
      ],
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({
    required this.testing,
    required this.result,
    required this.onTap,
  });
  final bool testing;
  final ({bool ok, String text})? result;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => NexioCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              result?.text ?? context.tr(testing ? '测试中…' : '尚未测试'),
              style: TextStyle(
                fontSize: 17,
                color: switch (result?.ok) {
                  true => context.accent,
                  false => Theme.of(context).colorScheme.error,
                  null => context.summaryColor,
                },
              ),
            ),
          ),
          const SizedBox(width: 12),
          NexioPress(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36, minWidth: 72),
              decoration: BoxDecoration(
                color: context.accent.withValues(
                  alpha: onTap == null ? .38 : .84,
                ),
                borderRadius: BorderRadius.circular(100),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: Text(
                context.tr('测试'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
