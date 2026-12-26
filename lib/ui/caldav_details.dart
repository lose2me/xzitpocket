part of 'caldav.dart';

const _intervals = {
  6: '每 6 小时',
  12: '每 12 小时',
  24: '每天',
  72: '每 3 天',
  168: '每周',
};
const _location =
    '事件地点（LOCATION）支持\n「地点｜教师」或「地点 | 教师」\n导入时自动拆分教室与教师\n仅填写一处时另一处留空,不可省略分隔符';
const _summary = '新增 %d 更新 %d 移除 %d';
String _semester(BuildContext c, Schedule target, {bool derived = false}) =>
    c.fmt(
      derived
          ? '目标课表为空：将以最早一节日程所在周的周一（%s）作为开学日，共 %d 周；学期外的日程会被忽略'
          : '沿用目标课表开学日（%s），共 %d 周',
      [target.start.iso.replaceAll('-', '/'), target.weeks],
    );

String _planText(BuildContext context, CalDavPlan plan) {
  final p = plan.preview;
  final term = plan.target;
  return [
    context.fmt('目标课表：%s', [term.schedule.name]),
    context.fmt('将写入 %d 门课程（%d 条日程）', [plan.count, p.occurrences]),
    context.fmt(_summary, [plan.added, plan.updated, plan.removed]),
    if (p.incomplete || p.cancelled + p.allDay > 0)
      context.fmt('跳过：全天 %d 已取消 %d 不支持的重复规则 %d 无效 %d', [
        p.allDay,
        p.cancelled,
        p.unsupported,
        p.invalid,
      ]),
    _semester(
      context,
      term.fresh ? p.schedule : term.schedule,
      derived: term.fresh,
    ),
  ].join('\n');
}

class _History extends StatelessWidget {
  const _History(this.history);
  final CalDavHistory history;
  String stamp(int value) {
    final d = DateTime.fromMillisecondsSinceEpoch(value);
    return "${d.iso.replaceAll('-', '/')} ${digits(d.hour)}:${digits(d.minute)}";
  }

  @override
  Widget build(BuildContext context) {
    final next = history.next;
    final entries = [
      ('上次导入', history.last > 0 ? stamp(history.last) : context.tr('尚未导入')),
      if (history.last > 0) ('上次结果', context.fmt(_summary, history.counts)),
      (
        '下次自动导入',
        next != null
            ? stamp(next)
            : context.tr(history.hours > 0 ? '满足条件后导入' : '已关闭'),
      ),
      if (history.failure.isNotEmpty) ('上次失败', context.tr(history.failure)),
    ];
    return NexioCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      children: [
        for (final (label, value) in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    context.tr(label),
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: context.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  flex: 2,
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: label == '上次失败'
                          ? Theme.of(context).colorScheme.error
                          : context.summaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
