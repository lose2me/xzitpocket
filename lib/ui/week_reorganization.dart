import '../domain/schedule.dart';
import '../domain/teaching_weeks.dart';
import 'edit_sheet.dart';
import 'kit.dart';

String _dates(DateTime start, DateTime end, {bool compact = false}) {
  final last = compact && end.year == start.year
      ? end.shortDate
      : end.iso.replaceAll('-', '/');
  return '${start.iso.replaceAll('-', '/')}–$last';
}

String weekRuleDescription(BuildContext c, Schedule term, WeekRule r) {
  String part(int w, int from, int to) =>
      '${c.fmt('原始第%d周', [w])} ${_dates(term.originalDate(w, from), term.originalDate(w, to))}';
  return '${part(r.first, 1, r.cut)} + ${part(r.second, r.cut + 1, 7)} → ${c.fmt('教学第%d周', [term.teachingWeek(r)])}';
}

Future<void> editTeachingWeek(BuildContext context, [WeekRule? rule]) async {
  final model = context.read;
  final change = WeekReorganization(model.schedule, rule);
  final initial = change.initial();
  if (initial == null) {
    context.toast('当前课表没有可用的原始周次可重组');
    return;
  }
  final result = await sheet<List<WeekRule>>(
    context,
    _WeekEditor(change, initial),
    full: true,
  );
  if (result == null || !context.mounted) return;
  change.term.rules = result;
  model.changed();
}

class _WeekEditor extends StatefulWidget {
  const _WeekEditor(this.change, this.initial);
  final WeekReorganization change;
  final WeekRule initial;
  @override
  State<_WeekEditor> createState() => _WeekEditorState();
}

class _WeekEditorState extends State<_WeekEditor> {
  late WeekRule rule = widget.initial;
  Schedule get term => widget.change.term;
  String label(int w) => context.fmt('原始第%d周', [w]);
  String dates(int w) =>
      _dates(term.originalDate(w, 1), term.originalDate(w, 7));

  Future<void> pick(bool first) async {
    final w = await wheel(
      context,
      '选择原始周',
      first ? rule.first : rule.second,
      1,
      widget.change.lastWeek,
      format: label,
      preview: dates,
    );
    if (!mounted || w == null) return;
    setState(
      () => rule = first
          ? WeekRule(w, rule.second, rule.cut)
          : WeekRule(rule.first, w, rule.cut),
    );
  }

  Widget part(bool first) {
    final week = first ? rule.first : rule.second;
    return NexioCard(
      color: context.card.withValues(alpha: .65),
      children: [
        NexioTile(
          context.tr(first ? '上半段周次' : '下半段周次'),
          subtitle: '${label(week)} ${dates(week)}',
          onTap: () => pick(first),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr(first ? '上半段星期' : '下半段星期'),
                      style: heading.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                  Flexible(
                    fit: FlexFit.loose,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        context.tr('连续范围'),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 13,
                          color: context.ink.withValues(alpha: .6),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              NexioRangeGrid(
                count: 7,
                columns: 7,
                label: (day) => context.weekday(day, short: true),
                haptics: context.read.prefs.flag('haptic', true),
                enabled: (d) => first ? d < 7 : d > 1,
                fixedAnchor: first ? 1 : 7,
                selection: {
                  for (int d = 1; d <= 7; d++)
                    if ((d <= rule.cut) == first) d,
                },
                onChanged: (days) {
                  final cut = first ? days.length : 7 - days.length;
                  setState(() => rule = WeekRule(rule.first, rule.second, cut));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.change;
    final error = change.error(rule);
    final edit = change.previous != null;
    return EditSheet(
      edit ? '编辑教学周重组规则' : '添加教学周重组规则',
      onSave: error == null
          ? () => Navigator.pop(context, change.withRule(rule))
          : null,
      child: EditForm(
        children: [
          part(true),
          smallGap,
          part(false),
          smallGap,
          _WeekPreview(change, rule, error),
          if (edit)
            DeleteAction(
              '删除教学周重组规则',
              '删除后，受影响的后续教学周会重新计算。确定删除这条规则吗？',
              () => Navigator.pop(context, change.others),
            ),
        ],
      ),
    );
  }
}

class _WeekPreview extends StatelessWidget {
  const _WeekPreview(this.change, this.rule, this.error);
  final WeekReorganization change;
  final WeekRule rule;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context;
    final date = change.term.originalDate;
    final pauseStart = date(rule.first, rule.cut + 1);
    final pauseEnd = date(rule.second, rule.cut);
    final color = c.accent;
    final ink = c.ink;
    final outcome = error == null
        ? '${c.fmt('合并为%s', [c.week(change.weekOf(rule))])} ${c.fmt('后续顺延 +%d周', [rule.second - rule.first])}'
        : c.tr(error!);
    final status = error == null ? color : Theme.of(c).colorScheme.error;
    return NexioCard(
      color: c.card.withValues(alpha: .65),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          spacing: 8,
          children: [
            Text(c.tr('重组预览'), style: heading.copyWith(fontSize: 16)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: status.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Text(
                outcome,
                style: TextStyle(
                  color: status,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        if (error == null) ...[
          const SizedBox(height: 10),
          _Period(
            c.fmt('上半段 原第%d周', [rule.first]),
            _dates(date(rule.first, 1), pauseStart.addDays(-1), compact: true),
            color,
            first: true,
          ),
          _Period(
            c.tr('课程暂停'),
            _dates(pauseStart, pauseEnd, compact: true),
            ink.withValues(alpha: .70),
          ),
          _Period(
            c.fmt('下半段 原第%d周', [rule.second]),
            _dates(pauseEnd.addDays(1), date(rule.second, 7), compact: true),
            ink.withValues(alpha: .10),
            last: true,
          ),
        ],
      ],
    );
  }
}

class _Period extends StatelessWidget {
  const _Period(
    this.title,
    this.range,
    this.dot, {
    this.first = false,
    this.last = false,
  });
  final String title, range;
  final Color dot;
  final bool first, last;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      PositionedDirectional(
        start: 3.5,
        top: first ? 12 : 0,
        bottom: last ? 12 : 0,
        width: 1,
        child: ColoredBox(color: context.ink.withValues(alpha: .09)),
      ),
      PositionedDirectional(
        start: 0,
        top: 8,
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
        ),
      ),
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 18, top: 3, bottom: 3),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            Text(
              range,
              style: TextStyle(
                color: context.ink.withValues(alpha: .6),
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
