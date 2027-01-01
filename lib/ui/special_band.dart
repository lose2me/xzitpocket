import '../domain/special.dart';
import 'kit.dart';
import 'card_overlay.dart';
import 'chrome.dart';

class SpecialBand extends StatelessWidget {
  const SpecialBand({
    super.key,
    required this.block,
    required this.days,
    required this.style,
    required this.chrome,
    required this.active,
    required this.onChanged,
  });
  final Json block;
  final List<int> days;
  final Json style;
  final ScheduleChrome chrome;
  final bool active;
  final ValueChanged<List<Json>> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = objects(block['items']);
    final radius = style.real('radius', 10).clamp(0.0, 48.0);
    final ink = chrome.dark ? Colors.white : Colors.black;
    final strength = style.real('colorStrength', .12) / .12;
    Color fill(Color color, double alpha) =>
        color.withValues(alpha: (alpha * strength).clamp(0.0, 1.0));
    final tint = active
        ? fill(context.scheduleAccent, .16)
        : fill(ink, chrome.dark ? .06 : .04);
    final surface = style.str('wallpaper').isEmpty
        ? tint
        : Color.alphaBlend(chrome.courseSurface(style), tint);
    final itemColor = fill(ink, .06);
    final itemShape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius * .8),
    );
    Widget name(String value) => Text(
      value,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: ink.withValues(
          alpha: chrome.dark && items.isNotEmpty ? .78 : .74,
        ),
      ),
    );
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
                    decoration: ShapeDecoration(
                      color: itemColor,
                      shape: itemShape,
                    ),
                    child: name(
                      item.str('name').trim().isEmpty
                          ? context.tr('未命名')
                          : item.str('name'),
                    ),
                  ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(2),
      child: scheduleBand(
        context,
        style: style,
        radius: radius,
        color: surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (items.isEmpty)
              Center(
                child: name(
                  block.str('name').trim().isEmpty
                      ? context.tr('特殊课程')
                      : block.str('name'),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: segments,
            ),
          ],
        ),
      ),
    );
  }
}

String describeDays(BuildContext context, Set<int> days) => days.isEmpty
    ? context.tr('点选下方星期（不连续可分段保存）')
    : [
        for (final (start, end) in weekdayRanges(days))
          start == end
              ? context.weekday(start)
              : '${context.weekday(start)}–${context.weekday(end)}',
      ].join(' / ');

String specialSummary(BuildContext context, Json block) {
  final time = "${block.str('startTime')}–${block.str('endTime')}";
  if (objects(block['items']).isEmpty) return time;
  final days = block.activeDays;
  return '$time ${days.length == 7 ? context.tr('每天') : describeDays(context, days)}';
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
  final selected = editing != null
      ? blockDays(editing)
      : day == null
      ? {1, 2, 3, 4, 5}.difference(occupied)
      : {day};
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
        return GlassDialog.bottom(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SheetTitle(editing == null ? '添加安排' : '编辑安排'),
                NexioTextField(
                  inDialog: true,
                  label: context.tr('名称'),
                  autofocus: true,
                  initialValue: name,
                  onChanged: (v) => update(() => name = v.trim()),
                  onSubmitted: (_) {
                    if (valid) save();
                  },
                  textInputAction: TextInputAction.done,
                ),
                gap,
                Text(
                  describeDays(context, selected),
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
                    foregroundColor: const Color(0xfff44336),
                    primary: false,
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
