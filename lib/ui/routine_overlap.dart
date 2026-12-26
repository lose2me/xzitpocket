import '../domain/routine.dart';
import '../domain/special.dart';
import 'card_overlay.dart';
import 'kit.dart';

String _section(BuildContext context, Lesson lesson) => context.fmt(
  const ['上午第%d节', '下午第%d节', '晚上第%d节'][lesson.period],
  [lesson.relative],
);

String _pair(BuildContext context, String first, String second, int? weekday) {
  final pair = context.fmt('%s 与 %s', [first, second]);
  return weekday == null ? pair : '${context.weekday(weekday)} $pair';
}

String sectionConflictText(BuildContext context, SectionOverlap conflict) =>
    _pair(
      context,
      _section(context, conflict.first),
      _section(context, conflict.second),
      conflict.weekday,
    );

void showSectionConflict(BuildContext context, SectionOverlap conflict) {
  showCardOverlay<void>(
    context,
    (c) => DialogPanel(
      title: c.tr('时间重叠'),
      summary: '${sectionConflictText(c, conflict)}\n${c.tr('存在时间重叠，请重新设置')}',
      children: [
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: NexioButton(
            c.tr('完成'),
            primary: false,
            flat: true,
            onPressed: () => Navigator.pop(c),
          ),
        ),
      ],
    ),
  );
}

Future<bool> confirmSpecialOverlaps(
  BuildContext context,
  List<SpecialOverlap> overlaps,
) async {
  String name(String label) => label == '特殊课程' ? context.tr(label) : label;
  final pairs = {
    for (final conflict in overlaps)
      _pair(
        context,
        conflict.lesson == null
            ? name(conflict.otherBlock!)
            : _section(context, conflict.lesson!),
        name(conflict.block),
        conflict.weekday,
      ),
  };
  return await showCardOverlay<bool>(
        context,
        (c) => DialogPanel(
          title: c.tr('时间重叠（可继续保存）'),
          summary: pairs.join('\n'),
          children: [
            const SizedBox(height: 4),
            Text(
              c.tr('特殊课程会排在该时段之前，确认无误可继续保存'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.actionColor,
                fontSize: 12,
                letterSpacing: 0,
              ),
            ),
            SheetActions(
              () => Navigator.pop(c, true),
              ok: '仍然保存',
              cancel: '返回修改',
              top: 16,
            ),
          ],
        ),
      ) ??
      false;
}
