import '../domain/course.dart';
import 'kit.dart';
import 'operation.dart';

/// Review only imported data. Changes are returned as a selection and applied
/// after the caller confirms the import mode.
class ImportCourses extends StatefulWidget {
  const ImportCourses(this.courses, {super.key, this.selected});
  final List<CourseRecord> courses;
  final List<CourseRecord>? selected;
  @override
  State<ImportCourses> createState() => _CourseSelection();
}

class _CourseSelection extends State<ImportCourses> {
  late final included = (widget.selected ?? widget.courses).toSet();
  String query = '';
  @override
  Widget build(BuildContext context) {
    final list = widget.courses
        .where(
          (c) =>
              '${c.title} ${c.room} ${c.teacher}'.toLowerCase().contains(query),
        )
        .toList();
    final selected = list.isNotEmpty && list.every(included.contains);
    return PageShell(
      '选择导入课程',
      bottom: NexioButton(
        '${context.tr('确定')} (${included.length})',
        onPressed: included.isEmpty
            ? null
            : () => Navigator.pop(
                context,
                widget.courses.where(included.contains).toList(),
              ),
      ),
      children: [
        NexioSearch(
          hint: context.tr('搜索课程'),
          onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
        ),
        gap,
        if (list.isEmpty)
          const Note('暂无课程')
        else ...[
          NexioCard(
            children: [
              ToggleTile(
                query.isEmpty ? '全选' : '全选搜索结果',
                selected,
                (v) => setState(() {
                  if (v) {
                    included.addAll(list);
                  } else {
                    included.removeAll(list);
                  }
                }),
              ),
            ],
          ),
          gap,
          for (final item in list) ...[
            NexioCard(
              children: [
                CheckboxListTile(
                  value: included.contains(item),
                  activeColor: context.accent,
                  title: Text(item.title, style: heading),
                  subtitle: Text(
                    [
                      context.courseTimes(item),
                      if (item.room.isNotEmpty || item.teacher.isNotEmpty)
                        '${item.room} ${item.teacher}'.trim(),
                      if (item.note.isNotEmpty) item.note,
                    ].join('\n'),
                  ),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      included.add(item);
                    } else {
                      included.remove(item);
                    }
                  }),
                ),
              ],
            ),
            smallGap,
          ],
        ],
      ],
    );
  }
}
