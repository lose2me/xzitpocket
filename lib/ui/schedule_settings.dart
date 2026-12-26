import 'routine_dialogs.dart';
import 'catalog.dart';
import 'holidays.dart';
import 'kit.dart';
import 'routines.dart';

class ScheduleSettings extends StatelessWidget {
  const ScheduleSettings({super.key, this.embedded = false, this.onEntered});
  final VoidCallback? onEntered;
  final bool embedded;
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final s = m.schedule;
    final week = s.weekAt(m.today);
    return PageShell(
      '课表管理',
      embedded: embedded,
      children: [
        NexioCard(
          children: [
            NexioTile(
              context.tr('开始上课日期'),
              detail: s.start.iso.replaceAll('-', '/'),
              onTap: () async {
                final d = await pickDate(context, s.start, help: '开始上课日期');
                if (d != null) {
                  s.start = d;
                  m.changed();
                }
              },
            ),
            NexioTile(
              context.tr('当前周数'),
              detail: week < 1
                  ? context.tr('未开学')
                  : week > s.weeks
                  ? context.tr('已结束')
                  : context.week(week),
              onTap: () async {
                final w = await wheel(
                  context,
                  '当前周数',
                  week,
                  1,
                  s.weeks,
                  format: (v) => context.week(v),
                );
                if (w != null) {
                  s.setCurrentWeek(w, m.today);
                  m.changed();
                }
              },
            ),
            NexioTile(
              context.tr('本学期总周数'),
              detail: context.fmt('共%d周', [s.weeks]),
              onTap: () async {
                final w = await wheel(
                  context,
                  '本学期总周数',
                  s.weeks,
                  1,
                  100,
                  format: (v) => context.fmt('%d周', [v]),
                );
                if (w != null) {
                  s.weeks = w;
                  m.changed();
                }
              },
            ),
            NexioTile(
              context.tr('课表节数'),
              detail: context.fmt('上%d 下%d 晚%d', [
                s.routine.counts[0],
                s.routine.counts[1],
                s.routine.counts[2],
              ]),
              onTap: () => sectionCounts(context),
            ),
            NexioTile(
              context.tr('上课时间'),
              detail: planName(context, s.routine.forDate(m.today)),
              onTap: () => context.push(const RoutinesPage()),
            ),
            NexioTile(
              context.tr('节假日与调休'),
              onTap: () => context.push(const HolidaysPage()),
            ),
          ],
        ),
        gap,
        NexioCard(
          children: [
            ToggleTile('智能显示周末', s.smartWeekend, (v) {
              s.smartWeekend = v;
              m.changed();
            }, subtitle: '开启后隐藏无课的周六日'),
            if (!m.comparing)
              ToggleTile('显示非本周课程', s.showInactive, (v) {
                s.showInactive = v;
                m.changed();
              }),
          ],
        ),
        NexioSection(context.tr('其他')),
        NexioCard(
          children: [
            if (!m.comparing)
              NexioTile(
                context.tr('排班模式'),
                subtitle: context.tr('同时对比多个课表的排班情况'),
                onTap: () async {
                  if (await confirm(
                        context,
                        '进入排班模式',
                        '将切换到排班课表模式，可同时对比多个课表的排班情况。确定进入？',
                      ) &&
                      context.mounted) {
                    m.setComparison(true);
                    onEntered?.call();
                  }
                },
              ),
            NexioTile(
              context.tr('开启新学期'),
              subtitle: context.tr('复用当前课表设置，创建空课程的新课表'),
              onTap: () => newSemester(context, s),
            ),
          ],
        ),
      ],
    );
  }
}

class ShiftSettings extends StatelessWidget {
  const ShiftSettings({super.key, required this.onExit});
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexioSection(context.tr('选择对比课表')),
        NexioCard(
          children: [
            for (final s in m.library.schedules)
              MergeSemantics(
                child: NexioTile(
                  s.name,
                  subtitle: scheduleSummary(context, s),
                  chevron: false,
                  onTap: () => m.toggleComparison(s.name),
                  trailing: NexioCheckMark(
                    value: m.library.shifts.contains(s.name),
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 36, 16, 0),
          child: NexioPress(
            onTap: onExit,
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 50),
              decoration: ShapeDecoration(
                color: context.dark
                    ? context.card
                    : context.ink.withValues(alpha: .025),
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
              child: Text(
                context.tr('退出排班模式'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  color: Color(0xfff44336),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
