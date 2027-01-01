import 'edit_sheet.dart';
import 'kit.dart';

class WatchSheet extends StatelessWidget {
  const WatchSheet({
    super.key,
    required this.name,
    required this.targets,
    required this.sent,
    required this.activity,
    required this.result,
    required this.error,
    required this.onSearch,
    required this.onSend,
  });

  final String name;
  final List<Json> targets;
  final Set<String> sent;
  final String? activity, result, error;
  final VoidCallback? onSearch;
  final ValueChanged<Json> onSend;

  @override
  Widget build(BuildContext context) {
    final tablet = MediaQuery.sizeOf(context).width >= 600;
    final summary = TextStyle(
      fontSize: 14,
      letterSpacing: 0,
      color: context.summaryColor,
    );
    final searching = activity != null;
    final align = searching || targets.isEmpty
        ? Alignment.center
        : Alignment.topCenter;
    return SheetFrame(
      '导出到安卓手表',
      child: EditForm(
        children: [
          Text(
            name.isEmpty
                ? context.tr('选择要发送到的手表')
                : context.fmt('将「%s」发送到手表', [name]),
            style: summary,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          NexioCard(
            children: [
              SizedBox(
                height: tablet ? 320 : 260,
                child: Column(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: align,
                        child: SingleChildScrollView(
                          physics: bounce,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: searching
                              ? _status(context, summary)
                              : _results(context, summary),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: NexioButton(
                        context.tr('重新搜索'),
                        flat: true,
                        primary: false,
                        foregroundColor: context.accent,
                        onPressed: context.withHaptic(Haptic.tap, onSearch),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
        ],
      ),
    );
  }

  Widget _status(BuildContext context, TextStyle style) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 10),
        Flexible(child: Text(context.tr(activity!), style: style)),
      ],
    ),
  );

  Widget _results(BuildContext context, TextStyle style) {
    final message = error ?? result;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              context.tr(message),
              textAlign: TextAlign.center,
              style: style.copyWith(
                color: error == null
                    ? context.accent
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (targets.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              context.tr('没有找到安卓手表。请确认手表端已打开 Nexio 并停留在首页，且两边蓝牙都已开启。'),
              textAlign: TextAlign.center,
              style: style.copyWith(color: context.actionColor),
            ),
          ),
        for (final (index, target) in targets.indexed) ...[
          if (index > 0) const Divider(indent: 16, height: 1),
          _row(context, target),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, Json target) {
    final id = target.str('id');
    final done = sent.contains(id);
    return NexioPress(
      onTap: done ? null : context.withHaptic(Haptic.tap, () => onSend(target)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    target.str('name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    id,
                    style: TextStyle(
                      fontSize: 14,
                      letterSpacing: 0,
                      color: context.summaryColor,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              context.tr(done ? '已发送' : '发送'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: done ? context.summaryColor : context.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
