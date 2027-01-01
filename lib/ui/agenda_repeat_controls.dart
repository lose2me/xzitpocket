import '../domain/agenda.dart';
import 'agenda_repeat_labels.dart';
import 'agenda_repeat_dialog.dart';
import 'card_overlay.dart';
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

  static const _presets = {1: '每天', 2: '每周', 3: '每月', 5: '每年'};
  static const _custom = -1;

  int _selection(AgendaPattern p) {
    if (!p.repeating) return 0;
    if (p.interval != 1) return _custom;
    return switch (p.unit) {
      1 => 1,
      2 when p.days.length == 1 && p.days.first == date.weekday => 2,
      3 when p.monthDays.length == 1 && p.monthDays.first == date.day => 3,
      5
          when p.months.length == 1 &&
              p.months.first == date.month &&
              p.monthDays.length == 1 &&
              p.monthDays.first == date.day =>
        5,
      _ => _custom,
    };
  }

  Future<void> chooseRule(BuildContext context, AgendaPattern pattern) async {
    final selected = _selection(pattern);
    final result = await showCardOverlay<int>(context, (c) {
      Widget choice(int unit, String name) => NexioTile(
        c.tr(name),
        chevron: false,
        trailing: selected == unit
            ? NexioIcon(NexioSymbol.ok, color: c.accent)
            : null,
        onTap: c.withHaptic(Haptic.confirm, () => Navigator.pop(c, unit)),
      );
      return DialogPanel(
        title: c.tr('重复'),
        children: [
          NexioCard(color: c.chip, children: [choice(0, '不重复')]),
          gap,
          NexioCard(
            color: c.chip,
            children: [
              for (final item in _presets.entries) choice(item.key, item.value),
            ],
          ),
          gap,
          NexioCard(
            color: c.chip,
            children: [
              NexioTile(
                c.tr('自定义'),
                detail: selected == _custom ? c.repeatSummary(pattern) : null,
                detailFlex: 6,
                onTap: c.withHaptic(
                  Haptic.confirm,
                  () => Navigator.pop(c, _custom),
                ),
              ),
            ],
          ),
        ],
      );
    }, nested: true);
    if (result == null || !context.mounted) return;
    if (result == 0) {
      onChanged({});
      return;
    }
    final next = result == _custom
        ? await showCardOverlay<Json>(
            context,
            (_) => AgendaRepeatDialog(pattern),
            nested: true,
          )
        : <String, dynamic>{'unit': result, 'interval': 1};
    if (next == null || !context.mounted) return;
    onChanged({
      ...next,
      if (pattern.until case final date?)
        'until': date.iso
      else if (pattern.count > 0)
        'count': pattern.count,
    });
  }

  Future<void> end(BuildContext context, AgendaPattern pattern) async {
    final result = await showCardOverlay<Json>(
      context,
      (_) => AgendaRepeatEndDialog(pattern),
      nested: true,
    );
    if (result == null || !context.mounted) return;
    onChanged(
      {...value}
        ..remove('until')
        ..remove('count')
        ..addAll(result),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pattern = AgendaPattern(date, value);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NexioTile(
          context.tr('重复'),
          detail: context.repeatSummary(pattern),
          detailFlex: 7,
          onTap: () => chooseRule(context, pattern),
        ),
        NexioCardExpand(
          visible: pattern.repeating,
          builder: (c) => NexioTile(
            c.tr('结束重复'),
            detail: c.repeatEnding(pattern),
            detailFlex: 5,
            onTap: () => end(c, pattern),
          ),
        ),
      ],
    );
  }
}
