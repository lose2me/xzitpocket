import '../domain/routine.dart';
import 'kit.dart';
import 'routine_overlap.dart';

/// Quick settings edit the recipe. Only Apply replaces lesson times in
/// the open draft. Saving the plan itself is owned by the parent page.
class QuickTimes extends StatefulWidget {
  const QuickTimes(
    this.routine, {
    super.key,
    required this.expanded,
    required this.onToggle,
    required this.onApplied,
  });
  final Routine routine;
  final bool expanded;
  final ValueChanged<bool> onToggle;
  final VoidCallback onApplied;
  @override
  State<QuickTimes> createState() => _QuickTimesState();
}

class _QuickTimesState extends State<QuickTimes> {
  Json get data => widget.routine.data;
  static const longKeys = [
    'longBreakMorning',
    'longBreakAfternoon',
    'longBreakEvening',
  ];
  static const breakTitles = ['上午大课间休息', '下午大课间休息', '晚上大课间休息'];
  static const breakPickers = ['上午大课间设置', '下午大课间设置', '晚上大课间设置'];
  static const startTitles = ['上午开始时间', '下午开始时间', '晚上开始时间'];

  // Keep imported odd minutes in the choices, including on a no-op confirm.
  List<int> choices(int value, int min, int max) =>
      {for (var i = min; i <= max; i += 5) i, value}.toList()..sort();

  Widget minutes(String title, String key, int fallback, int min, int max) {
    final value = data.integer(key, fallback);
    return NexioTile(
      context.tr(title),
      detail: context.fmt('%d分钟', [value]),
      onTap: () async {
        final options = choices(value, min, max);
        final index = await wheel(
          context,
          key == 'shortBreak' ? '小课间休息时长' : title,
          options.indexOf(value),
          0,
          options.length - 1,
          format: (i) => context.fmt('%d分钟', [options[i]]),
        );
        if (index != null && mounted) {
          setState(() => data[key] = options[index]);
        }
      },
    );
  }

  Widget longBreak(int period, int count) {
    final key = longKeys[period];
    final after = data.integer('${key}Section', 2).clamp(1, count - 1);
    final length = data.integer(key, 20);
    final detail = context.fmt('第%d节后 %d分钟', [after, length]);
    Future<void> configure() async {
      final options = choices(length, 0, 60);
      final selection = await wheels(context, breakPickers[period], [
        (
          label: '',
          current: after,
          min: 1,
          max: count - 1,
          format: (i) => context.fmt('第%d节后', [i]),
        ),
        (
          label: '',
          current: options.indexOf(length),
          min: 0,
          max: options.length - 1,
          format: (i) => context.fmt('%d分钟', [options[i]]),
        ),
      ]);
      if (selection != null && mounted) {
        setState(() {
          data['${key}Section'] = selection.first;
          data[key] = options[selection.last];
        });
      }
    }

    if (individualBreaks) {
      final flag = '${key}Enabled';
      final enabled = data.flag(flag, data.flag('longBreakEnabled'));
      return ToggleTile(
        breakTitles[period],
        enabled,
        (value) => setState(() => data[flag] = value),
        subtitle: enabled ? detail : null,
        onTap: enabled ? configure : null,
      );
    }
    return NexioTile(
      context.tr(breakTitles[period]),
      detail: detail,
      detailFlex: 3,
      onTap: configure,
    );
  }

  bool get individualBreaks =>
      longKeys.any((key) => data.containsKey('${key}Enabled'));

  Widget start(int period) {
    final key = periodKeys[period], title = startTitles[period];
    final time =
        data.integer('${key}StartHour', [8, 14, 18][period]) * 60 +
        data.integer('${key}StartMinute', period == 2 ? 30 : 0);
    return NexioTile(
      context.tr(title),
      detail: hm(time),
      onTap: () async {
        final value = await pickTime(context, time, title: title, step: 5);
        if (value != null && mounted) {
          setState(() {
            data['${key}StartHour'] = value ~/ 60;
            data['${key}StartMinute'] = value % 60;
          });
        }
      },
    );
  }

  void apply() {
    try {
      widget.routine.applyQuickTimes();
      widget.onApplied();
      context.toast('课程时间已应用');
    } on SectionOverlap catch (e) {
      showSectionConflict(context, e);
    } on FormatException catch (e) {
      context.toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = widget.routine.counts;
    final enabled = data.flag('longBreakEnabled');
    return NexioCard(
      children: [
        ToggleTile('快捷设置时间', widget.expanded, widget.onToggle),
        NexioCardExpand(
          visible: widget.expanded,
          builder: (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              minutes('每节课时长', 'classDuration', 45, 40, 60),
              minutes('课间休息', 'shortBreak', 10, 0, 25),
              if (counts.any((n) => n > 1)) ...[
                if (!individualBreaks)
                  ToggleTile(
                    '大课间休息',
                    enabled,
                    (value) => setState(() => data['longBreakEnabled'] = value),
                  ),
                NexioCardExpand(
                  visible: individualBreaks || enabled,
                  builder: (_) => Column(
                    children: [
                      for (var i = 0; i < counts.length; i++)
                        if (counts[i] > 1) longBreak(i, counts[i]),
                    ],
                  ),
                ),
              ],
              for (var i = 0; i < counts.length; i++)
                if (counts[i] > 0) start(i),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: NexioButton(
                  context.tr('应用'),
                  flat: true,
                  onPressed: apply,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
