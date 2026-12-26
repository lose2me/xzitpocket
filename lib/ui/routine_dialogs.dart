import '../domain/plans.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import 'card_overlay.dart';
import 'kit.dart';

String planName(BuildContext context, Json plan) {
  final name = plan.str('name', '默认作息');
  return switch (name) {
    '' => context.tr('作息'),
    '默认作息' => context.tr(name),
    _ => name,
  };
}

Future<Json?> addRoutine(
  BuildContext context,
  Routine routine,
  DateTime today,
) => showCardOverlay(context, (_) => _AddRoutine(routine, today));

class _AddRoutine extends StatefulWidget {
  const _AddRoutine(this.routine, this.today);
  final Routine routine;
  final DateTime today;
  @override
  State<_AddRoutine> createState() => _AddRoutineState();
}

class _AddRoutineState extends State<_AddRoutine> {
  final name = TextEditingController();
  late final date = NexioDateController(
    DateTime(2000, widget.today.month, widget.today.day),
  );

  @override
  void dispose() {
    name.dispose();
    date.dispose();
    super.dispose();
  }

  void add() {
    final selected = date.value;
    final plan = {
      ...widget.routine.forDate(widget.today),
      'id': DateTime.now().microsecondsSinceEpoch,
      'name': name.text.trim().isEmpty
          ? context.tr('作息')
          : limited(name.text, 30),
      'effectiveMonth': selected.month,
      'effectiveDay': selected.day,
    }..remove('routines');
    if (widget.routine.plans.any((p) => samePlanDate(p, plan))) {
      context.toast('该日期已有作息，请换一个生效日期', brief: true);
      return;
    }
    Navigator.pop(context, plan);
  }

  @override
  Widget build(BuildContext context) => DialogPanel(
    title: context.tr('添加作息'),
    children: [
      NexioTextField(
        label: context.tr('作息名称'),
        controller: name,
        inDialog: true,
        maxLength: 30,
        textInputAction: TextInputAction.done,
      ),
      const SizedBox(height: 16),
      NexioDatePicker(
        controller: date,
        showYear: false,
        haptics: context.model.prefs.flag('haptic', true),
        format: (field, value) =>
            context.fmt(field == NexioDateField.month ? '%d月' : '%d日', [value]),
      ),
      smallGap,
      ListenableBuilder(
        listenable: date,
        builder: (c, _) => ListenableBuilder(
          listenable: Listenable.merge([date.month, date.day]),
          builder: (c, _) {
            final selected = date.value;
            return Text(
              c.fmt('即「%d月%d日」起使用这套时间', [selected.month, selected.day]),
              style: TextStyle(fontSize: 13, color: c.actionColor),
              textAlign: TextAlign.center,
            );
          },
        ),
      ),
      SheetActions(add, ok: '添加', top: 16),
    ],
  );
}

Future<Schedule?> copyRoutine(
  BuildContext context,
  List<Schedule> choices,
  int requiredSections,
) {
  var selected = choices.first;
  return showCardOverlay(
    context,
    (c) => StatefulBuilder(
      builder: (c, update) {
        final routine = selected.routine;
        final insufficient = routine.count < requiredSections;
        return DialogPanel(
          title: c.tr('从其他课表复制'),
          children: [
            NexioCard(
              color: c.chip,
              children: [
                OptionTile<Schedule>(
                  '选择课表',
                  selected,
                  {for (final item in choices) item: item.name},
                  (item) => update(() => selected = item),
                  subtitle: c.fmt('上午%d 下午%d 晚上%d %d 套作息', [
                    ...routine.counts,
                    routine.plans.length,
                  ]),
                  literalOptions: true,
                ),
              ],
            ),
            if (insufficient) ...[
              smallGap,
              Text(
                c.tr('目标作息节次不足，会隐藏已有课程'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            ],
            SheetActions(
              insufficient ? null : () => Navigator.pop(c, selected),
              ok: '确定复制',
              top: 16,
            ),
          ],
        );
      },
    ),
  );
}
