import '../domain/course.dart';
import '../domain/course_groups.dart';
import 'course_palette.dart';
import 'editor.dart';
import 'kit.dart';

class CourseGroupDetail extends StatelessWidget {
  const CourseGroupDetail(
    this.group, {
    super.key,
    required this.wide,
    required this.onRemove,
  });
  final CourseGroup group;
  final bool wide;
  final ValueChanged<CourseRecord> onRemove;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final schedule = m.schedule;
    final first = group.first;
    return PageShell(
      group.name,
      literalTitle: true,
      embedded: wide,
      actions: [
        IconButton(
          tooltip: context.tr('添加课程'),
          icon: const NexioIcon(NexioSymbol.add),
          onPressed: () => editMeeting(context, group.latest, add: true),
        ),
      ],
      contentSliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: NexioCard(
              padding: const EdgeInsets.all(16),
              children: [
                Text(context.tr('课程颜色'), style: heading),
                smallGap,
                CoursePalette(
                  first.color,
                  onChanged: (v) {
                    if (m.schedule != schedule ||
                        !schedule.containsCourse(group.name)) {
                      return;
                    }
                    schedule.saveGroup(
                      original: group.name,
                      name: group.name,
                      color: v,
                    );
                    m.changed();
                  },
                ),
              ],
            ),
          ),
          SliverList.builder(
            itemCount: group.records.length,
            itemBuilder: (c, i) {
              final record = group.records[i];
              return _Record(
                key: ValueKey(record.id),
                record,
                onEdit: () => editMeeting(context, record),
                onRemove: () => onRemove(record),
              );
            },
          ),
        ],
      ),
      children: const [],
    );
  }
}

class _Record extends StatelessWidget {
  const _Record(
    this.record, {
    super.key,
    required this.onEdit,
    required this.onRemove,
  });
  final CourseRecord record;
  final VoidCallback onEdit, onRemove;
  @override
  Widget build(BuildContext context) {
    final r = record;
    final time = r is Course
        ? '${context.weekday(r.day)} ${context.section(r)}'
        : '';
    Widget field(String label, String value) => NexioTile(
      context.tr(label),
      chevron: false,
      detail: value.isEmpty ? context.tr('未设置') : value,
      onTap: onEdit,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexioSection(time.isEmpty ? context.tr('未设置时间') : time),
        NexioCard(
          children: [
            field('地点', r.room),
            field('教师', r.teacher),
            if (r.note.isNotEmpty) field('备注', r.note),
            Divider(indent: 16, endIndent: 16, height: 1, color: context.chip),
            field('上课时间', time),
            field('上课周次', r is Course ? context.weeks(r.weeks) : ''),
          ],
        ),
        gap,
        NexioPress(
          onTap: onRemove,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            decoration: BoxDecoration(
              color: context.ink.withValues(alpha: .02),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const NexioIcon(
                  NexioSymbol.delete,
                  size: 19,
                  color: Color(0xffff3838),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    context.tr('删除'),
                    style: const TextStyle(
                      fontSize: 17,
                      color: Color(0xffff3838),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
