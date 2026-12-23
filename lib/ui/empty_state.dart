import 'app_context.dart';

/// The two sheets of paper used by Nexio's list and search placeholders.
class PageEmptyState extends StatelessWidget {
  const PageEmptyState(
    this.icon,
    this.title,
    this.summary, {
    super.key,
    this.action,
  });
  const PageEmptyState.courses({super.key, this.action})
    : icon = NexioSymbol.months,
      title = '暂无课程',
      summary = '添加课程或导入课表';
  final NexioSymbol icon;
  final String title, summary;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    final corners = BorderRadius.circular(12);
    Widget line(double width, double alpha) => Container(
      height: 3,
      width: width,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(1.5),
      ),
    );
    final illustration = SizedBox(
      width: 96,
      height: 92,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: const Offset(-8, -2),
            child: Transform.rotate(
              angle: -.20944,
              child: Container(
                width: 64,
                height: 78,
                decoration: ShapeDecoration(
                  shape: RoundedSuperellipseBorder(borderRadius: corners),
                  color: accent.withValues(alpha: .14),
                ),
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, 3),
            child: Container(
              width: 64,
              height: 78,
              decoration: ShapeDecoration(
                color: context.card,
                shape: RoundedSuperellipseBorder(
                  borderRadius: corners,
                  side: BorderSide(color: accent.withValues(alpha: .24)),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  NexioIcon(icon, size: 30, color: accent),
                  const SizedBox(height: 10),
                  line(34, .24),
                  const SizedBox(height: 5),
                  line(22, .16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: illustration),
          const SizedBox(height: 16),
          MergeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.tr(title),
                    textAlign: TextAlign.center,
                    style: heading.copyWith(fontSize: 18),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.tr(summary),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: context.ink.withValues(alpha: .6),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
