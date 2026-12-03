import 'package:flutter/widgets.dart';

import '../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import '../models/school_calendar.dart';
import '../ui/app_components.dart';

/// 课表顶部周信息：显示当前日期与第 N 周。
class WeekHeader extends StatelessWidget {
  final SemesterCalendar calendar;
  final int selectedWeek;
  final VoidCallback? onJumpToCurrentWeek;
  final int? currentWeek;
  final VoidCallback? onToggleSchedule;
  final Widget? refreshAction;
  final Widget? notice;
  final bool showingSecondarySchedule;
  final String secondaryScheduleTitle;

  /// 未登录时不显示「第 N 周 / 未开学」，仅保留日期。
  final bool showWeekNumber;

  const WeekHeader({
    super.key,
    required this.calendar,
    required this.selectedWeek,
    this.onJumpToCurrentWeek,
    this.currentWeek,
    this.onToggleSchedule,
    this.refreshAction,
    this.notice,
    this.showingSecondarySchedule = false,
    this.secondaryScheduleTitle = '正在预览第二课表',
    this.showWeekNumber = true,
  });

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final theme = context.theme;
    final cw = calendar.weekOf(today);
    final beforeStart = cw <= 0;

    return AppContentFrame(
      safeArea: false,
      topPadding: AppSpacing.xs,
      bottomPadding: AppSpacing.xs,
      child: SizedBox(
        // Keep the header height stable whether or not the optional week
        // buttons are visible; the timetable height depends on it.
        height: MediaQuery.textScalerOf(context).scale(44),
        child: Row(
          children: [
            Expanded(
              child:
                  notice ??
                  (showingSecondarySchedule
                      ? Text(
                          secondaryScheduleTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textStyles.title4.copyWith(
                            color: theme.colors.onSurface,
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${today.year}/${today.month}/${today.day}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textStyles.title3.copyWith(
                                color: theme.colors.onSurface,
                              ),
                            ),
                            if (showWeekNumber) ...[
                              const SizedBox(height: AppSpacing.micro),
                              Text(
                                beforeStart ? '未开学' : '第$selectedWeek周',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textStyles.footnote1.copyWith(
                                  color: theme.colors.onSurfaceSecondary,
                                ),
                              ),
                            ],
                          ],
                        )),
            ),
            if (currentWeek != null &&
                currentWeek != selectedWeek &&
                onJumpToCurrentWeek != null)
              AppIconButton(
                icon: selectedWeek < currentWeek!
                    ? PhosphorIconsRegular.arrowRight
                    : PhosphorIconsRegular.arrowLeft,
                onPress: onJumpToCurrentWeek,
                tooltip: '回到当前周',
              ),
            if (onToggleSchedule != null)
              AppIconButton(
                icon: PhosphorIconsRegular.arrowsLeftRight,
                onPress: onToggleSchedule,
                tooltip: showingSecondarySchedule ? '切换到主课表' : '切换到第二课表',
              ),
            ?refreshAction,
          ],
        ),
      ),
    );
  }
}
