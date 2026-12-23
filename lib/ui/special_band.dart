import '../domain/special.dart';
import 'kit.dart';
import 'card_overlay.dart';

class SpecialBand extends StatelessWidget {
  const SpecialBand({
    super.key,
    required this.block,
    required this.days,
    required this.ink,
    required this.onChanged,
  });
  final Json block;
  final List<int> days;
  final Color ink;
  final ValueChanged<List<Json>> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = objects(block['items']);
    final columns = [
      for (final day in days)
        items
            .where(
              (item) =>
                  day >= item.integer('startDay', 1) &&
                  day <= item.integer('endDay', 7),
            )
            .firstOrNull,
    ];
    final segments = <Widget>[];
    for (int i = 0; i < days.length; i++) {
      final start = i;
      final item = columns[i];
      // Filled neighbours sharing an assignment are one button, including
      // on a swapped workday. Each blank day remains independently editable.
      while (item != null && i + 1 < days.length && columns[i + 1] == item) {
        i++;
      }
      final day = days[start];
      segments.add(
        Expanded(
          flex: i - start + 1,
          child: NexioPress(
            label: item == null
                ? '${context.tr('添加安排')} ${context.weekday(day)}'
                : null,
            onTap: () async {
              final next = await editArrangement(
                context,
                items,
                item,
                day: day,
              );
              if (next != null && context.mounted) onChanged(next);
            },
            child: item == null
                ? const SizedBox.expand()
                : Container(
                    margin: EdgeInsets.fromLTRB(
                      start == 0 ? 4 : 2,
                      4,
                      i == days.length - 1 ? 4 : 2,
                      4,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: .06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _name(item.str('name')),
                  ),
          ),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: context.dark ? .07 : .04),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (items.isEmpty) Center(child: _name(block.str('name'))),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: segments,
          ),
        ],
      ),
    );
  }

  Widget _name(String value) => Text(
    value,
    textAlign: TextAlign.center,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: ink.withValues(alpha: .74),
    ),
  );
}

Future<List<Json>?> editArrangement(
  BuildContext context,
  List<Json> items,
  Json? editing, {
  int? day,
}) {
  final occupied = {
    for (final item in items)
      if (item != editing) ...blockDays(item),
  };
  final free =
      day ??
      [
        for (int i = 1; i <= 7; i++)
          if (!occupied.contains(i)) i,
      ].firstOrNull;
  final selected = editing != null ? blockDays(editing) : {?free};
  var name = editing?.str('name') ?? '';
  return showCardOverlay<List<Json>>(
    context,
    nested: true,
    (context) => StatefulBuilder(
      builder: (context, update) {
        final valid = name.isNotEmpty && selected.isNotEmpty;
        void save({bool delete = false}) => Navigator.pop(
          context,
          arrangeDays(items, editing, name, delete ? {} : selected),
        );
        return GlassDialog(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SheetTitle(editing == null ? '添加安排' : '编辑安排'),
                TextFormField(
                  autofocus: true,
                  initialValue: name,
                  onChanged: (v) => update(() => name = v.trim()),
                  onFieldSubmitted: (_) {
                    if (valid) save();
                  },
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: context.tr('名称'),
                    filled: true,
                    fillColor: context.chip,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: context.accent, width: 2),
                    ),
                  ),
                ),
                gap,
                Text(
                  (selected.toList()..sort())
                      .map((d) => context.weekday(d))
                      .join(' '),
                  style: TextStyle(fontSize: 14, color: context.secondary),
                ),
                gap,
                Row(
                  children: [
                    for (int i = 1; i <= 7; i++) ...[
                      if (i > 1) const SizedBox(width: 6),
                      Expanded(
                        child: Semantics(
                          selected: selected.contains(i),
                          enabled: !occupied.contains(i),
                          child: NexioPress(
                            onTap: occupied.contains(i)
                                ? null
                                : () => update(() {
                                    if (!selected.add(i)) selected.remove(i);
                                  }),
                            child: AnimatedContainer(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 160),
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: selected.contains(i)
                                    ? context.accent
                                    : context.chip,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  context.weekday(i, short: true),
                                  style: TextStyle(
                                    color: selected.contains(i)
                                        ? Colors.white
                                        : occupied.contains(i)
                                        ? context.secondary.withValues(
                                            alpha: .35,
                                          )
                                        : context.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                SheetActions(valid ? save : null, ok: '保存', top: 16),
                if (editing != null) ...[
                  gap,
                  NexioButton(
                    context.tr('删除安排'),
                    flat: true,
                    color: Colors.red,
                    onPressed: () => save(delete: true),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}
