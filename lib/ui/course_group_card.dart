import '../domain/course_groups.dart';
import 'app_theme.dart';
import 'kit.dart';

const _meta = TextStyle(fontSize: 13, height: 18 / 13);

class CourseGroupCard extends StatelessWidget {
  const CourseGroupCard(this.group, {super.key, this.selected = false});
  final CourseGroup group;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tint =
        systemCourseColors(context, group.first)?.tint ??
        Color(group.first.color);
    final ink = context.ink;
    final teachers = group.teachers, rooms = group.rooms;
    final times = {
      for (final c in group.meetings)
        '${context.weekday(c.day)} ${context.section(c)}',
    };
    Widget meta(Widget icon, String value) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: icon),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _meta.copyWith(color: ink.withValues(alpha: .72)),
          ),
        ),
      ],
    );
    Widget chip(String text, {bool count = false}) => Container(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: context.dark ? .18 : .15),
        borderRadius: BorderRadius.circular(count ? 5 : 6),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: count ? 6 : 7,
        vertical: count ? 2 : 3,
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: ink.withValues(alpha: count ? .75 : .85),
          fontSize: count ? 11 : 11.5,
          height: count ? 14 / 11 : 15 / 11.5,
        ),
      ),
    );
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      decoration: ShapeDecoration(
        color: tint.withValues(alpha: .12),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
          side: selected
              ? BorderSide(
                  color: tint,
                  width: 2,
                  strokeAlign: BorderSide.strokeAlignCenter,
                )
              : BorderSide.none,
        ),
      ),
      padding: EdgeInsets.all(selected ? 13 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 16,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  group.name,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 22 / 16,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (group.records.length > 1) ...[
                const SizedBox(width: 6),
                chip(context.fmt('%d 节', [group.records.length]), count: true),
              ],
            ],
          ),
          if (teachers.isNotEmpty || rooms.isNotEmpty)
            const SizedBox(height: 10),
          if (teachers.isNotEmpty)
            meta(
              Icon(
                Icons.person_outline_rounded,
                size: 13,
                color: ink.withValues(alpha: .45),
              ),
              teachers,
            ),
          if (teachers.isNotEmpty && rooms.isNotEmpty)
            const SizedBox(height: 4),
          if (rooms.isNotEmpty)
            meta(
              NexioIcon(
                NexioSymbol.location,
                size: 13,
                color: ink.withValues(alpha: .45),
              ),
              rooms,
            ),
          if (teachers.isNotEmpty || rooms.isNotEmpty) smallGap,
          if (times.isEmpty)
            Text(
              context.tr('点击设置时间'),
              style: _meta.copyWith(color: context.accent),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final timing in times.take(4)) chip(timing),
                if (times.length > 4) chip('+${times.length - 4}'),
              ],
            ),
        ],
      ),
    );
  }
}

class NewCourseCard extends StatelessWidget {
  const NewCourseCard({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => NexioPress(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 132),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: ShapeDecoration(
        color: context.ink.withValues(alpha: .028),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          NexioIcon(NexioSymbol.add, size: 30, color: context.secondary),
          smallGap,
          Text(
            context.tr('新建课程'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.secondary, fontSize: 14),
          ),
        ],
      ),
    ),
  );
}
