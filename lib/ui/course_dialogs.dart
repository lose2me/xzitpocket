import '../domain/schedule.dart';
import 'card_overlay.dart';
import 'kit.dart';

/// Both choices return true for the entire series, false for one week
/// and null when dismissed.
Future<bool?> pasteRange(BuildContext context, String title, Rect anchor) =>
    showCardOverlay<bool>(
      context,
      (c) => DialogPanel(
        title: c.tr('粘贴课程'),
        summary: c.fmt('选择「%s」的粘贴范围', [title]),
        children: [
          SheetActions(
            () => Navigator.pop(c, false),
            cancel: '全部周',
            onCancel: () => Navigator.pop(c, true),
            ok: '当前周',
            okColor: c.accent,
            top: 30,
          ),
        ],
      ),
      nested: true,
      anchorPoint: anchor.center,
    );

Future<bool?> deleteCourse(
  BuildContext context,
  Occurrence event,
  Rect? anchor,
) {
  var all = false;
  return showCardOverlay<bool>(
    context,
    (c) => StatefulBuilder(
      builder: (c, update) => DialogPanel(
        title: c.tr(all ? '删除课程' : '删除本周课程'),
        summary: all
            ? c.fmt('确定要删除「%s」的全部课程吗？\n此操作不可撤销。', [event.title])
            : c.fmt('确定要删除「%s」在第%d周的课程吗？\n此操作不可撤销。', [event.title, event.week]),
        children: [
          Semantics(
            checked: all,
            child: NexioPress(
              onTap: () => update(() => all = !all),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Row(
                  children: [
                    NexioCheckMark(value: all),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.tr('删除全部周'),
                            style: TextStyle(fontSize: 16, color: c.ink),
                          ),
                          Text(
                            all
                                ? c.tr('删除该课程的所有周次')
                                : c.fmt('关闭则仅删除第%d周', [event.week]),
                            style: TextStyle(
                              fontSize: 14,
                              color: c.actionColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SheetActions(
            () => Navigator.pop(c, all),
            ok: '删除',
            okColor: const Color(0xfff44336),
            top: 16,
          ),
        ],
      ),
    ),
    nested: true,
    anchorPoint: anchor?.center,
  );
}
