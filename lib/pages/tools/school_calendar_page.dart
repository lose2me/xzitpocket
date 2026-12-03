import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import '../../models/school_calendar.dart';
import '../../ui/app_components.dart';

/// 校历展示页：连续网格（不按月分块），每月 1 日用「9.1/10.1」标注。
/// 左侧一整条「周」栏带浅色背景，与右侧日期网格平衡；表头「周」不落在背景上。
class SchoolCalendarPage extends StatelessWidget {
  const SchoolCalendarPage({super.key});

  static const _weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];
  static const _weekLabelWidth = 28.0;
  static const _rowHeight = 46.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: semesterCalendar,
      builder: (context, _) {
        final theme = context.theme;
        final calendar = semesterCalendar;
        final days = calendar.days;
        if (days.isEmpty) {
          return AppPage(
            title: '校历',
            child: AppPageBody(
              child: AppStateView(
                icon: PhosphorIconsRegular.calendarSlash,
                title: '校历数据为空',
              ),
            ),
          );
        }

        return AppPage(
          title: '学校校历',
          child: AppPageListView(
            maxWidth: AppLayout.resultMaxWidth,
            topPadding: AppSpacing.sm,
            bottomPadding: AppSpacing.xxl,
            children: [
              // 图例靠左，右侧提示文字；整体上移。
              Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _legendDot(theme, theme.colors.secondaryContainer, '周末'),
                      const SizedBox(width: AppSpacing.sm),
                      _legendDot(theme, theme.semantic.makeupBackground, '调休'),
                      const SizedBox(width: AppSpacing.sm),
                      _legendDot(theme, theme.semantic.holidayBackground, '放假'),
                      const SizedBox(width: AppSpacing.sm),
                      _legendDot(
                        theme,
                        theme.colors.primary,
                        '今日',
                        outlined: true,
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '可能会发生变动',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textStyles.footnote1.copyWith(
                        color: theme.colors.onSurfaceSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildGrid(theme, calendar),
            ],
          ),
        );
      },
    );
  }

  Widget _legendDot(
    MiuixThemeData theme,
    Color color,
    String label, {
    bool outlined = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: outlined ? null : color,
            border: outlined ? Border.all(color: color, width: 1.5) : null,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textStyles.footnote1.copyWith(
            color: theme.colors.onSurfaceSecondary,
          ),
        ),
      ],
    );
  }

  /// 整体网格：表头「周 + 一二三四五六日」在无背景行；下方是「左栏周列（连续背景）+ 日期网格」。
  Widget _buildGrid(MiuixThemeData theme, SemesterCalendar calendar) {
    final days = calendar.days;
    final offset = days.first.date.weekday - 1; // 1=周一 → 第 0 列
    final rowItems = <SchoolDay?>[...List.filled(offset, null), ...days];
    while (rowItems.length % 7 != 0) {
      rowItems.add(null);
    }
    final rowCount = rowItems.length ~/ 7;

    final headerStyle = theme.textStyles.footnote1.copyWith(
      color: theme.colors.onSurfaceSecondary,
    );

    // 表头：周 + 一二三四五六日（不落在背景上）
    final headerRow = Row(
      children: [
        SizedBox(
          width: _weekLabelWidth,
          child: Center(child: Text('周', style: headerStyle)),
        ),
        for (final label in _weekdayLabels)
          Expanded(
            child: Center(child: Text(label, style: headerStyle)),
          ),
      ],
    );

    // 周列：连续背景，只在表格下方，数字居中
    final weekCells = <Widget>[];
    for (var i = 0; i < rowCount; i++) {
      final real = rowItems.sublist(i * 7, i * 7 + 7).whereType<SchoolDay>();
      final week = real.isEmpty ? '' : '${calendar.weekOf(real.first.date)}';
      weekCells.add(
        SizedBox(
          height: _rowHeight,
          child: Center(
            child: Text(
              week,
              style: headerStyle.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }
    final weekColumn = Container(
      width: _weekLabelWidth,
      decoration: BoxDecoration(
        color: theme.colors.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(children: weekCells),
    );

    // 日期行
    final dayRows = <Widget>[];
    for (var i = 0; i < rowItems.length; i += 7) {
      final weekRow = rowItems.sublist(i, i + 7);
      dayRows.add(
        SizedBox(
          height: _rowHeight,
          child: Row(
            children: [
              for (final item in weekRow)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(1),
                    child: item == null
                        ? const SizedBox.shrink()
                        : _dayCell(theme, item),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        headerRow,
        const SizedBox(height: AppSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            weekColumn,
            const SizedBox(width: 4),
            Expanded(child: Column(children: dayRows)),
          ],
        ),
      ],
    );
  }

  Widget _dayCell(MiuixThemeData theme, SchoolDay day) {
    final hasName = day.name.isNotEmpty;
    final isHoliday = day.isHoliday;
    final isMakeupClass = day.isMakeupClass;
    final isMonthStart = day.date.day == 1;
    final isWeekend = day.weekday == 6 || day.weekday == 7;
    final now = DateTime.now();
    final isToday =
        day.date.year == now.year &&
        day.date.month == now.month &&
        day.date.day == now.day;

    // 校历状态色走主题语义色，暗色模式下自动切换。
    final semantic = theme.semantic;
    final Color bg;
    final Color fg;
    if (isHoliday) {
      bg = semantic.holidayBackground;
      fg = semantic.holidayForeground;
    } else if (isMakeupClass) {
      bg = semantic.makeupBackground;
      fg = semantic.makeupForeground;
    } else if (isWeekend) {
      bg = theme.colors.secondaryContainer;
      fg = theme.colors.onSurfaceSecondary;
    } else {
      bg = theme.colors.surfaceContainer;
      fg = theme.colors.onSurface;
    }
    // 每月 1 日用「月.日」标注，其余显示日号。
    final label = isMonthStart
        ? '${day.date.month}.${day.date.day}'
        : '${day.date.day}';

    return Container(
      height: 44,
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isToday ? theme.colors.primary : theme.colors.dividerLine,
          width: isToday ? 1.5 : 0.5,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textStyles.body1.copyWith(
              color: fg,
              fontWeight: isMonthStart || hasName
                  ? FontWeight.w700
                  : FontWeight.w500,
            ),
          ),
          if (hasName)
            Text(
              day.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textStyles.footnote1.copyWith(
                color: fg,
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}
