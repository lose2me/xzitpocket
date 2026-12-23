import '../domain/agenda.dart';
import 'kit.dart';
import 'card_overlay.dart';

enum _Unit {
  minute('分钟', '提前 %d 分钟', 1, 0, 59),
  hour('小时', '提前 %d 小时', 60, 0, 23),
  day('天', '提前 %d 天', 1440, 1, Agenda.maxReminderDays);

  const _Unit(this.label, this.before, this.minutes, this.min, this.max);
  final String label, before;
  final int minutes, min, max;
  static _Unit of(int value) =>
      value == 0 ? minute : values.lastWhere((u) => value % u.minutes == 0);

  NexioPickerController controller(int amount) =>
      NexioPickerController(initial: amount, min: min, max: max, wrap: true);
}

class AgendaReminder extends StatelessWidget {
  const AgendaReminder({
    super.key,
    required this.minutes,
    required this.exam,
    required this.onChanged,
  });
  final int? minutes;
  final bool exam;
  final ValueChanged<int?> onChanged;

  String label(BuildContext context, int? value) {
    if (value == null) return context.tr('不提醒');
    if (value == 0) return context.tr(exam ? '考试开始时' : '日程开始时');
    final unit = _Unit.of(value);
    return context.fmt(unit.before, [value ~/ unit.minutes]);
  }

  Future<void> open(BuildContext context) async {
    bool custom = false;
    final result = await showCardOverlay<({int? minutes})>(context, (c) {
      void done(int? value) => Navigator.pop(c, (minutes: value));
      Widget choice(int? value) => NexioTile(
        label(c, value),
        onTap: () => done(value),
        chevron: false,
        trailing: minutes == value
            ? NexioIcon(NexioSymbol.ok, color: c.accent)
            : null,
      );
      final fill = c.chip;
      return GlassDialog(
        alignment: Alignment.bottomCenter,
        tint: c.card.withValues(alpha: c.dark ? .84 : .80),
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetTitle('提醒'),
              StatefulBuilder(
                builder: (c, update) => resizeContent(
                  c,
                  alignment: Alignment.bottomCenter,
                  child: custom
                      ? _Wheels(minutes ?? 15, done)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NexioCard(color: fill, children: [choice(null)]),
                            gap,
                            NexioCard(
                              color: fill,
                              children: [
                                choice(0),
                                NexioTile(
                                  c.tr('自定义'),
                                  detail: (minutes ?? 0) > 0
                                      ? label(c, minutes)
                                      : null,
                                  onTap: () => update(() => custom = true),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    }, nested: true);
    if (result != null && context.mounted) onChanged(result.minutes);
  }

  @override
  Widget build(BuildContext context) => NexioTile(
    context.tr('提醒'),
    detail: label(context, minutes),
    onTap: () => open(context),
  );
}

class _Wheels extends StatefulWidget {
  const _Wheels(this.minutes, this.done);
  final int minutes;
  final ValueChanged<int> done;

  @override
  State<_Wheels> createState() => _WheelsState();
}

class _WheelsState extends State<_Wheels> {
  late final initial = _Unit.of(widget.minutes);
  late final unit = NexioPickerController(
    initial: initial.index,
    max: _Unit.values.length - 1,
    wrap: true,
  );
  late NexioPickerController amount = initial.controller(
    widget.minutes ~/ initial.minutes,
  );

  void changeUnit(int i) {
    final old = amount;
    setState(() => amount = _Unit.values[i].controller(old.value));
    old.dispose();
  }

  @override
  void dispose() {
    amount.dispose();
    unit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final haptics = context.model.prefs.flag('haptic', true);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: NexioNumberPicker(
                key: ObjectKey(amount),
                controller: amount,
                haptics: haptics,
                label: context.tr('提前提醒时间'),
                itemHeight: 60,
              ),
            ),
            Expanded(
              child: NexioNumberPicker(
                controller: unit,
                format: (i) => context.tr(_Unit.values[i].label),
                onChanged: changeUnit,
                haptics: haptics,
                label: context.tr('提醒单位'),
                itemHeight: 60,
              ),
            ),
          ],
        ),
        SheetActions(() {
          final chosen = _Unit.values[unit.value];
          widget.done(
            amount.value.clamp(chosen.min, chosen.max) * chosen.minutes,
          );
        }, top: 16),
      ],
    );
  }
}
