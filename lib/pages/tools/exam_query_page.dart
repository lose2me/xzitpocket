import 'dart:async';

import 'package:flutter_miuix/miuix.dart';

import '../../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:flutter/widgets.dart';

import '../../models/academic.dart';
import '../../services/cas_service.dart';
import '../../services/preferences_storage.dart';
import '../../services/talker.dart';
import '../../services/tools_data_manager.dart';
import '../../utils/exam_utils.dart';
import '../../utils/snackbar_helper.dart';
import '../../ui/app_components.dart';

class ExamQueryPage extends StatefulWidget {
  final ExamResult result;
  final String studentId;
  final String password;
  final PreferencesStorage preferencesStorage;

  const ExamQueryPage({
    super.key,
    required this.result,
    required this.studentId,
    required this.password,
    required this.preferencesStorage,
  });

  @override
  State<ExamQueryPage> createState() => _ExamQueryPageState();
}

class _ExamQueryPageState extends State<ExamQueryPage> {
  late ExamResult _result;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _result = widget.result;
    if (!PreferencesStorage.isCacheValid(
      widget.preferencesStorage.getExamCacheTime(),
      const Duration(minutes: 5),
    )) {
      unawaited(_refresh(showError: false));
    }
  }

  Future<void> _refresh({bool showError = true}) async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      final result = await ToolsDataManager.instance.refreshExam(
        widget.studentId,
        widget.password,
        widget.preferencesStorage,
      );
      if (!mounted) return;
      if (result == null) {
        if (showError) {
          showAppSnackBar(context, '刷新失败', severity: ToastSeverity.error);
        }
        return;
      }
      setState(() {
        if (!identical(result, _result)) _result = result;
      });
    } on AuthException catch (e, stackTrace) {
      talker.error('考试详情刷新失败', e, stackTrace);
      if (mounted && showError) {
        showAppSnackBar(context, e.message, severity: ToastSeverity.error);
      }
    } catch (e, stackTrace) {
      talker.error('考试详情况刷新异常', e, stackTrace);
      if (mounted && showError) {
        showAppSnackBar(context, '刷新失败', severity: ToastSeverity.error);
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  int? _daysUntil(String time) {
    final d = parseExamDate(time);
    if (d == null) return null;
    final today = DateTime.now();
    return DateTime(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime(today.year, today.month, today.day)).inDays;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final now = DateTime.now();
    final exams =
        _result.exams.where((e) {
          final d = parseExamDate(e.time);
          return d == null || !d.isBefore(now);
        }).toList()..sort((a, b) {
          final da = parseExamDate(a.time);
          final db = parseExamDate(b.time);
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });

    return AppPage(
      title: '考试安排',
      onRefresh: _refresh,
      refreshing: _isRefreshing,
      child: _isRefreshing && exams.isEmpty
          ? _buildSkeleton()
          : exams.isEmpty
          ? AppPageBody(
              maxWidth: AppLayout.resultMaxWidth,
              child: const AppStateView(
                icon: PhosphorIconsRegular.calendarCheck,
                title: '暂无考试安排',
                description: '点击右上角刷新',
              ),
            )
          : AppPageListView(
              maxWidth: AppLayout.resultMaxWidth,
              topPadding: AppSpacing.sm,
              bottomPadding: AppSpacing.xxl,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Text(
                    '还剩 ${exams.length} 门考试，比格咬它',
                    textAlign: TextAlign.center,
                    style: theme.textStyles.body2.copyWith(
                      color: theme.colors.onSurfaceSecondary,
                    ),
                  ),
                ),
                for (final exam in exams) _buildExamCard(theme, exam),
              ],
            ),
    );
  }

  Widget _buildSkeleton() {
    return AppPageListView(
      maxWidth: AppLayout.resultMaxWidth,
      topPadding: AppSpacing.sm,
      bottomPadding: AppSpacing.xxl,
      children: [
        AppSkeleton(
          label: '正在加载考试安排',
          child: Column(
            // 占位卡片要和真实卡片一样撑满列表宽度，否则会缩成内容宽度。
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: AppSkeletonBox(width: 176, height: 20)),
              const SizedBox(height: AppSpacing.md),
              for (var index = 0; index < 4; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        // 标题行是 tileTitle（24），时间行是 bodySmall（20），
                        // 中间还有 8 + 4 的间距，占位高度和真实卡片一致。
                        AppSkeletonBox(width: 180, height: 24),
                        SizedBox(height: AppSpacing.sm),
                        Padding(
                          padding: EdgeInsets.only(top: AppSpacing.xs),
                          child: AppSkeletonBox(width: 132, height: 20),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExamCard(MiuixThemeData theme, ExamItem exam) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    exam.title,
                    style: theme.textStyles.title4.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (exam.location.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    PhosphorIconsRegular.mapPin,
                    size: 16,
                    color: theme.colors.onSurfaceSecondary,
                  ),
                  const SizedBox(width: AppSpacing.micro),
                  Text(
                    exam.location,
                    style: theme.textStyles.body2.copyWith(
                      color: theme.colors.onSurfaceSecondary,
                    ),
                  ),
                ],
                if (exam.isResit) ...[
                  const SizedBox(width: AppSpacing.sm),
                  MiuixBadge(
                    containerColor: theme.colors.errorContainer,
                    contentColor: theme.colors.onErrorContainer,
                    child: const Text('补考'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (exam.time.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.clock,
                      size: 16,
                      color: theme.colors.onSurfaceSecondary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        exam.time,
                        style: theme.textStyles.body2.copyWith(
                          color: theme.colors.onSurfaceSecondary,
                        ),
                      ),
                    ),
                    if (_daysUntil(exam.time) case final days? when days >= 0)
                      Text(
                        '$days 天',
                        style: theme.textStyles.body2.copyWith(
                          color: theme.colors.onSurfaceSecondary,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
