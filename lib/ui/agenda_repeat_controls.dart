import '../domain/agenda.dart';
import 'kit.dart';

class AgendaRepeatControls extends StatelessWidget {
  const AgendaRepeatControls({
    super.key,
    required this.date,
    required this.value,
    required this.onChanged,
  });
  final DateTime date;
  final Json value;
  final ValueChanged<Json> onChanged;

  static const units = ['不重复', '每天', '每周', '每月', '每月按星期', '每年'];
  static const positions = {
    1: '第一个',
    2: '第二个',
    3: '第三个',
    4: '第四个',
    5: '第五个',
    -1: '最后一个',
  };
  static const endings = {0: '永不', 1: '按日期结束', 2: '按次数结束'};

  void change(String key, Object data) => onChanged({...value, key: data});

  Future<void> end(BuildContext context, AgendaPattern pattern) async {
    final selected = await choose(
      context,
      '结束重复',
      endings,
      selected: pattern.until != null
          ? 1
          : pattern.count > 0
          ? 2
          : 0,
    );
    if (!context.mounted || selected == null) return;
    final next = {...value}
      ..remove('count')
      ..remove('until');
    if (selected == 1) {
      final end = await pickDate(context, pattern.until ?? date);
      if (end == null) return;
      next['until'] = end.iso;
    } else if (selected == 2) {
      final count = await wheel(
        context,
        '重复次数',
        pattern.count > 0 ? pattern.count : 5,
        1,
        99,
        format: (i) => context.fmt('%d 次', [i]),
      );
      if (count == null) return;
      next['count'] = count;
    }
    if (context.mounted) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final pattern = AgendaPattern(date, value);
    final unit = pattern.repeating ? pattern.unit : 0;
    Widget grid(
      String key,
      int n,
      int columns,
      List<int> selected,
      String Function(int) label,
    ) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: NexioRangeGrid(
          key: ValueKey('agenda-$key'),
          count: n,
          columns: columns,
          selection: selected.toSet(),
          label: label,
          haptics: context.model.prefs.flag('haptic', true),
          onChanged: (s) {
            if (s.isNotEmpty) change(key, s.toList()..sort());
          },
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NexioTile(
          context.tr('重复'),
          detail: context.tr(units[unit]),
          onTap: () async {
            final v = await choose(
              context,
              '重复',
              units.asMap(),
              selected: unit,
            );
            if (v == null || !context.mounted || v == unit) return;
            onChanged(
              v == 0
                  ? {}
                  : {
                      'unit': v,
                      'interval': 1,
                      if (v == 4)
                        'ordinal':
                            date.day + 7 >
                                DateTime(date.year, date.month + 1, 0).day
                            ? -1
                            : (date.day - 1) ~/ 7 + 1,
                    },
            );
          },
        ),
        if (unit > 0) ...[
          NexioTile(
            context.tr('重复间隔'),
            detail: '${pattern.interval}',
            onTap: () async {
              final v = await wheel(context, '重复间隔', pattern.interval, 1, 99);
              if (v != null && context.mounted) change('interval', v);
            },
          ),
          if (unit == 4)
            NexioTile(
              context.tr('每月第几个'),
              detail: context.tr(positions[pattern.ordinal]!),
              onTap: () async {
                final v = await choose(
                  context,
                  '每月第几个',
                  positions,
                  selected: pattern.ordinal,
                );
                if (v != null && context.mounted) change('ordinal', v);
              },
            ),
          if (unit == 2 || unit == 4)
            grid(
              'days',
              7,
              7,
              pattern.days,
              (i) => context.weekday(i, short: true),
            ),
          if (unit == 3) ...[
            grid('monthDays', 31, 7, pattern.monthDays, (i) => '$i'),
            ToggleTile('每月最后一天', pattern.monthDays.contains(-1), (enabled) {
              final days = pattern.monthDays.toSet();
              if (enabled) {
                days.add(-1);
              } else {
                days.remove(-1);
              }
              change('monthDays', days.toList()..sort());
            }),
          ],
          if (unit == 5) ...[
            NexioSection(context.tr('重复月份')),
            grid('months', 12, 6, pattern.months, (i) => '$i'),
          ],
          NexioTile(
            context.tr('结束重复'),
            detail: [
              if (pattern.until case final until?) until.iso,
              if (pattern.count > 0) context.fmt('%d 次', [pattern.count]),
              if (pattern.until == null && pattern.count == 0) context.tr('永不'),
            ].join(' '),
            onTap: () => end(context, pattern),
            onLongPress: () => onChanged(
              {...value}
                ..remove('until')
                ..remove('count'),
            ),
          ),
        ],
      ],
    );
  }
}
