import 'kit.dart';

class ConnectionCard extends StatelessWidget {
  const ConnectionCard({
    super.key,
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
          ServiceAction('测试', onTap: onTap),
        ],
      ),
    ],
  );
}

class ServiceAction extends StatelessWidget {
  const ServiceAction(
    this.label, {
    super.key,
    required this.onTap,
    this.primary = true,
  });
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  @override
  Widget build(BuildContext context) => Semantics(
    enabled: onTap != null,
    button: true,
    child: NexioPress(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: 36, minWidth: primary ? 72 : 64),
        decoration: BoxDecoration(
          color: primary
              ? context.accent.withValues(alpha: onTap == null ? .38 : .84)
              : context.chip,
          borderRadius: BorderRadius.circular(100),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        child: Text(
          context.tr(label),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: primary
                ? Theme.of(context).colorScheme.onPrimary
                : context.ink,
          ),
        ),
      ),
    ),
  );
}
