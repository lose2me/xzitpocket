import 'dart:async';

import 'package:flutter_miuix/miuix.dart';

import '../../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/config_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../models/academic.dart';
import '../../models/app_settings.dart';
import '../../providers/app_settings_provider.dart';
import '../../services/credential_storage.dart';
import '../../services/talker.dart';
import '../../services/preferences_storage.dart';
import '../../services/tools_data_manager.dart';
import '../../utils/exam_utils.dart';
import '../../utils/snackbar_helper.dart';
import '../../ui/app_components.dart';
import '../../services/control_service.dart';
import 'exam_query_page.dart';
import 'grade_query_page.dart';
import 'campus_card_page.dart';
import 'network_management_page.dart';
import 'power_query_page.dart';
import 'repair_page.dart';
import 'teacher_evaluation_page.dart';
import 'school_calendar_page.dart';
import 'book_list_page.dart';

class ToolsPage extends ConsumerStatefulWidget {
  const ToolsPage({super.key});

  static final globalKey = GlobalKey<ToolsPageState>();

  @override
  ConsumerState<ToolsPage> createState() => ToolsPageState();
}

class ToolsPageState extends ConsumerState<ToolsPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _manager = ToolsDataManager.instance;
  bool _refreshingTabData = false;

  @override
  void initState() {
    super.initState();
    _manager.addListener(_onManagerUpdate);
  }

  @override
  void dispose() {
    _manager.removeListener(_onManagerUpdate);
    super.dispose();
  }

  void _onManagerUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> refreshData({bool forceRefresh = false}) async {
    if (_refreshingTabData) return;
    setState(() => _refreshingTabData = true);
    try {
      final creds = await _ensureCredentials(showPrompt: forceRefresh);
      if (creds == null || !mounted) return;

      final prefs = ref.read(preferencesStorageProvider);
      final hidden = ref.read(appSettingsProvider).hiddenServiceFeatures;
      bool visible(AppServiceFeature feature) => !hidden.contains(feature);
      final refreshed = await _manager.refreshOnTabSwitch(
        studentId: creds.studentId,
        password: creds.password,
        prefs: prefs,
        roomId: prefs.getSavedPowerRoomId(),
        loadYktData: visible(AppServiceFeature.campusCard),
        loadPowerData: visible(AppServiceFeature.power),
        loadExamData: visible(AppServiceFeature.exams),
        forceRefresh: forceRefresh,
      );
      if (!mounted || !forceRefresh) return;
      if (refreshed == false) {
        showAppSnackBar(
          context,
          '服务数据刷新失败，请检查网络后重试',
          severity: ToastSeverity.error,
        );
      } else if (refreshed == null) {
        showAppSnackBar(context, '暂无可刷新的数据');
      }
    } finally {
      if (mounted) setState(() => _refreshingTabData = false);
    }
  }

  // ── Open methods ──

  /// Unified not-logged-in feedback for every service entry.
  void _requireLogin() {
    showAppSnackBar(context, '此功能需登录使用', severity: ToastSeverity.warning);
  }

  bool get _loggedIn {
    final studentId = ref.read(configProvider).studentId;
    return studentId != null && studentId.isNotEmpty;
  }

  Future<({String studentId, String password})?> _ensureCredentials({
    bool showPrompt = true,
  }) async {
    final config = ref.read(configProvider);
    if (config.studentId == null || config.studentId!.isEmpty) {
      if (showPrompt) _requireLogin();
      return null;
    }
    final password = await CredentialStorage.getSavedPassword();
    if (password == null || password.isEmpty) {
      if (mounted && showPrompt) {
        _requireLogin();
      }
      return null;
    }
    return (studentId: config.studentId!, password: password);
  }

  void _trackServiceOpen(String screen) {
    unawaited(
      ControlService.instance.track(
        'service_open',
        properties: {'screen': screen},
      ),
    );
  }

  Future<void> _openTool<T>({
    required bool loading,
    required String logLabel,
    required String routeName,
    required String screen,
    required T? Function() getData,
    required Future<bool> Function(
      String sid,
      String pwd,
      PreferencesStorage prefs,
    )
    load,
    required Widget Function(T data, String sid, String pwd) buildPage,
    bool requiresCampus = false,
  }) async {
    if (loading) return;
    talker.info('[ACTION] $logLabel');

    // 未登录时统一先提示「此功能需登录使用」，不做网络/校园网探测。
    final creds = await _ensureCredentials();
    if (creds == null || !mounted) return;

    final hasNet = await _manager.checkInternetAvailable();
    if (!hasNet) {
      if (mounted) {
        showAppSnackBar(context, '请连接网络', severity: ToastSeverity.warning);
      }
      return;
    }

    if (requiresCampus) {
      final campusOk = await _manager.checkCampusNetwork();
      if (!campusOk) {
        if (mounted) {
          showAppSnackBar(context, '请连接校园网', severity: ToastSeverity.warning);
        }
        return;
      }
    }

    final hadData = getData() != null;
    if (!hadData) {
      final prefs = ref.read(preferencesStorageProvider);
      await load(creds.studentId, creds.password, prefs);
      if (!mounted || getData() == null) return;
    }
    if (!mounted) return;
    _trackServiceOpen(screen);
    Navigator.of(context).push(
      appRoute(
        name: routeName,
        builder: (_) =>
            buildPage(getData() as T, creds.studentId, creds.password),
      ),
    );
  }

  Future<void> _openExamQuery() => _openTool(
    loading: _manager.examLoading,
    logLabel: '打开考试安排',
    routeName: AppRouteNames.exams,
    screen: 'exams',
    getData: () => _manager.exams,
    load: _manager.loadExam,
    buildPage: (data, sid, pwd) => ExamQueryPage(
      result: data,
      studentId: sid,
      password: pwd,
      preferencesStorage: ref.read(preferencesStorageProvider),
    ),
  );

  Future<void> _openYkt() async {
    talker.info('[ACTION] 打开一卡通查询');
    final creds = await _ensureCredentials();
    if (creds == null ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final prefs = ref.read(preferencesStorageProvider);
    final result = _manager.ykt;
    _trackServiceOpen('campus_card');
    await Navigator.of(context).push(
      appRoute(
        name: AppRouteNames.campusCard,
        builder: (_) => CampusCardPage(
          result: result,
          studentId: creds.studentId,
          password: creds.password,
          preferencesStorage: prefs,
        ),
      ),
    );
  }

  Future<void> _openRepair() => _openTool(
    loading: _manager.repairLoading,
    logLabel: '打开极速报修',
    routeName: AppRouteNames.repair,
    screen: 'repair',
    getData: () => _manager.repair,
    load: _manager.loadRepair,
    buildPage: (data, sid, pwd) => RepairPage(
      initialResult: data,
      studentId: sid,
      password: pwd,
      preferencesStorage: ref.read(preferencesStorageProvider),
    ),
  );

  Future<void> _openNetAuth() => _openTool(
    loading: _manager.netAuthLoading,
    logLabel: '打开网络管理',
    routeName: AppRouteNames.networkManagement,
    screen: 'network',
    getData: () => _manager.netAuth,
    load: _manager.loadNetAuth,
    buildPage: (data, sid, pwd) => NetworkManagementPage(
      result: data,
      account: sid,
      password: pwd,
      preferencesStorage: ref.read(preferencesStorageProvider),
    ),
  );

  Future<void> _openSchoolCalendar() async {
    if (!_loggedIn) {
      _requireLogin();
      return;
    }
    final prefs = ref.read(preferencesStorageProvider);
    try {
      final changed = await ControlService.instance
          .refreshSchoolCalendarIfChanged(prefs);
      if (changed) {
        await ref.read(scheduleProvider.notifier).applyCloudAdjustments();
      }
    } catch (error, stackTrace) {
      talker.warning('打开校历时刷新失败', error, stackTrace);
    }
    if (!mounted) return;
    _trackServiceOpen('school_calendar');
    await Navigator.of(context).push(
      appRoute(
        name: AppRouteNames.schoolCalendar,
        builder: (_) => const SchoolCalendarPage(),
      ),
    );
  }

  Future<void> _openBookList() async {
    final hasNet = await _manager.checkInternetAvailable();
    if (!hasNet) {
      if (mounted) {
        showAppSnackBar(context, '请连接网络', severity: ToastSeverity.warning);
      }
      return;
    }
    final creds = await _ensureCredentials();
    if (creds == null || !mounted) return;
    await Navigator.of(context).push(
      appRoute(
        name: AppRouteNames.bookList,
        builder: (_) => BookListPage(
          studentId: creds.studentId,
          password: creds.password,
          preferencesStorage: ref.read(preferencesStorageProvider),
        ),
      ),
    );
  }

  Future<void> _openJp() async {
    await _openTool(
      loading: _manager.jpLoading,
      logLabel: '打开教师评价',
      routeName: AppRouteNames.teacherEvaluation,
      screen: 'teacher_evaluation',
      getData: () => _manager.jp,
      load: _manager.loadJp,
      requiresCampus: true,
      buildPage: (data, _, _) => TeacherEvaluationPage(result: data),
    );
  }

  Future<void> _openGradeQuery() async {
    final hasNet = await _manager.checkInternetAvailable();
    if (!hasNet) {
      if (mounted) {
        showAppSnackBar(context, '请连接网络', severity: ToastSeverity.warning);
      }
      return;
    }
    final creds = await _ensureCredentials();
    if (creds == null || !mounted) return;
    _trackServiceOpen('academic');
    Navigator.of(context).push(
      appRoute(
        name: AppRouteNames.academic,
        builder: (_) => GradeQueryPage(
          studentId: creds.studentId,
          password: creds.password,
          preferencesStorage: ref.read(preferencesStorageProvider),
        ),
      ),
    );
  }

  // ── Power refresh (manual) ──

  Future<void> _refreshPower() async {
    if (!_loggedIn) {
      _requireLogin();
      return;
    }

    if (!_manager.isCampusNetworkAvailable) {
      showAppSnackBar(context, '请连接校园网', severity: ToastSeverity.warning);
      return;
    }

    final hasNet = await _manager.checkInternetAvailable();
    if (!hasNet) {
      if (mounted) {
        showAppSnackBar(context, '请连接网络', severity: ToastSeverity.warning);
      }
      return;
    }

    final prefs = ref.read(preferencesStorageProvider);
    final roomId = prefs.getSavedPowerRoomId();
    if (roomId == null || roomId.isEmpty) return;

    await _manager.loadPower(roomId, prefs);
    if (!mounted) return;
    if (_manager.powerError != null) {
      showAppSnackBar(
        context,
        _manager.powerError!,
        severity: ToastSeverity.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = context.theme;
    final settings = ref.watch(appSettingsProvider);
    final hidden = settings.hiddenServiceFeatures;
    bool visible(AppServiceFeature feature) => !hidden.contains(feature);
    final roomId = ref.watch(savedRoomIdProvider);
    final hasRoom = roomId != null && roomId.isNotEmpty;
    final config = ref.watch(configProvider);

    ref.listen(savedRoomIdProvider, (prev, next) {
      _manager.clearPower();
      if (visible(AppServiceFeature.power) && next != null && next.isNotEmpty) {
        final prefs = ref.read(preferencesStorageProvider);
        unawaited(_manager.loadPower(next, prefs));
      }
    });

    final cards = <Widget>[];
    void addCard(Widget card) {
      if (cards.isNotEmpty) {
        cards.add(const SizedBox(height: AppSpacing.listGap));
      }
      cards.add(card);
    }

    final showCampusCard = visible(AppServiceFeature.campusCard);
    final showPower = visible(AppServiceFeature.power);
    if (showCampusCard && showPower) {
      addCard(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildYktCard(theme)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildPowerCard(
                  theme,
                  hasRoom,
                  roomId,
                  config.studentId,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (showCampusCard) {
      addCard(_buildYktCard(theme));
    } else if (showPower) {
      addCard(_buildPowerCard(theme, hasRoom, roomId, config.studentId));
    }

    if (visible(AppServiceFeature.exams)) addCard(_buildExamCard(theme));
    final entries = <Widget>[];
    if (visible(AppServiceFeature.academic)) {
      entries.add(
        _buildSimpleCard(
          icon: PhosphorIconsRegular.graduationCap,
          title: '学业情况',
          onTap: _openGradeQuery,
        ),
      );
    }
    if (visible(AppServiceFeature.network)) {
      entries.add(
        _buildSimpleCard(
          icon: PhosphorIconsRegular.wifiHigh,
          title: '网络管理',
          onTap: _manager.netAuthLoading ? null : _openNetAuth,
        ),
      );
    }
    if (visible(AppServiceFeature.repair)) {
      entries.add(
        _buildSimpleCard(
          icon: PhosphorIconsRegular.wrench,
          title: '极速报修',
          onTap: _manager.repairLoading ? null : _openRepair,
        ),
      );
    }
    if (visible(AppServiceFeature.calendar)) {
      entries.add(
        _buildSimpleCard(
          icon: PhosphorIconsRegular.calendarDots,
          title: '学校校历',
          onTap: _openSchoolCalendar,
        ),
      );
    }
    entries.add(
      _buildSimpleCard(
        icon: PhosphorIconsRegular.bookOpen,
        title: '教材查询',
        onTap: _openBookList,
      ),
    );
    if (visible(AppServiceFeature.teacherEvaluation)) {
      entries.add(
        _buildSimpleCard(
          icon: PhosphorIconsRegular.chatTeardropDots,
          title: '教师评价',
          // 未登录/未连校园网由 _openJp 内部给出统一提示，不再静默禁用。
          onTap: _manager.jpLoading ? null : _openJp,
        ),
      );
    }
    addCard(MiuixCard(child: Column(children: entries)));

    return AppPage(
      title: '服务',
      root: true,
      onRefresh: showCampusCard || showPower || visible(AppServiceFeature.exams)
          ? () => refreshData(forceRefresh: true)
          : null,
      refreshing: _refreshingTabData,
      child: AppPageListView(
        maxWidth: AppLayout.resultMaxWidth,
        bottomPadding: AppSpacing.xxl,
        children: cards,
      ),
    );
  }

  Widget _buildSimpleCard({
    required IconData icon,
    required String title,
    required VoidCallback? onTap,
  }) => MiuixArrowPreference(
    title: title,
    startAction: MiuixIcon(icon: icon),
    onClick: onTap,
  );

  Widget _buildExamCard(MiuixThemeData theme) {
    final now = DateTime.now();
    final exams =
        _manager.exams?.exams.where((e) {
          final d = parseExamDate(e.time);
          return d == null || !d.isBefore(now);
        }).toList()?..sort((a, b) {
          final da = parseExamDate(a.time);
          final db = parseExamDate(b.time);
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });
    final nextExam = exams != null && exams.isNotEmpty ? exams.first : null;

    String examTimeLabel(ExamItem exam) {
      final d = parseExamDate(exam.time);
      if (d == null) return exam.time;
      final today = DateTime.now();
      final days = DateTime(
        d.year,
        d.month,
        d.day,
      ).difference(DateTime(today.year, today.month, today.day)).inDays;
      if (days < 0) return exam.time;
      final tag = switch (days) {
        0 => '今天',
        1 => '明天',
        2 => '后天',
        _ => '剩 $days 天',
      };
      return '${exam.time} [$tag]';
    }

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onPress: _openExamQuery,
      child: Row(
        children: [
          Expanded(
            child: nextExam != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            PhosphorIconsRegular.fileMagnifyingGlass,
                            color: theme.colors.primary,
                            size: 18,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '考试安排',
                            style: theme.textStyles.body2.copyWith(
                              color: theme.colors.onSurfaceSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        nextExam.title,
                        style: theme.textStyles.title4.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (nextExam.time.isNotEmpty)
                        Text(
                          examTimeLabel(nextExam),
                          style: theme.textStyles.body2.copyWith(
                            color: theme.colors.onSurfaceSecondary,
                          ),
                        ),
                    ],
                  )
                : Row(
                    children: [
                      Icon(
                        PhosphorIconsRegular.fileMagnifyingGlass,
                        color: theme.colors.primary,
                        size: 22,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text('考试安排', style: theme.textStyles.title4),
                    ],
                  ),
          ),
          if (_manager.examLoading)
            const SizedBox(
              width: 18,
              height: 18,
              child: MiuixCircularProgressIndicator(size: 20),
            )
          else
            Icon(
              PhosphorIconsRegular.caretRight,
              color: theme.colors.onSurfaceSecondary,
            ),
        ],
      ),
    );
  }

  Widget _buildYktCard(MiuixThemeData theme) {
    final balance = _manager.ykt?.balance;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onPress: _openYkt,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    MiuixIcon(icon: PhosphorIconsRegular.creditCard, size: 16),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        '一卡通查询',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textStyles.body2.copyWith(
                          color: theme.colors.onSurfaceSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (balance != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text('${balance.balance} 元', style: theme.textStyles.title2),
                ],
              ],
            ),
          ),
          if (_manager.yktLoading)
            const SizedBox(
              width: 18,
              height: 18,
              child: MiuixCircularProgressIndicator(size: 20),
            )
          else
            Icon(
              PhosphorIconsRegular.caretRight,
              color: theme.colors.onSurfaceSecondary,
            ),
        ],
      ),
    );
  }

  Widget _buildPowerCard(
    MiuixThemeData theme,
    bool hasRoom,
    String? roomId,
    String? studentId,
  ) {
    final data = _manager.power;
    final campusAvailable = _manager.isCampusNetworkAvailable;
    final campusChecking =
        _manager.campusNetworkStatus == CampusNetworkStatus.checking;
    // 电费单位与电费页联动（持久化，需求 3）。
    final showMoney = ref
        .read(preferencesStorageProvider)
        .getPowerUnitShowMoney();

    String statusText;
    TextStyle? statusStyle;
    // 先检测校园网连接，再考虑是否已填写宿舍号。
    if (!campusAvailable) {
      statusText = campusChecking ? '正在检测校园网' : '请连接校园网';
      statusStyle = theme.textStyles.body2.copyWith(
        color: theme.colors.onSurfaceSecondary,
      );
    } else if (!hasRoom) {
      statusText = '请先在「我的」中设置宿舍号';
      statusStyle = theme.textStyles.body2.copyWith(
        color: theme.colors.onSurfaceSecondary,
      );
    } else if (data != null) {
      statusText = showMoney
          ? '${powerAmountAsMoney(data.available, data.price)} 元'
          : '${powerAmountAsKwh(data.available)} 度';
      statusStyle = theme.textStyles.title2;
    } else if (_manager.powerLoading) {
      statusText = '';
      statusStyle = null;
    } else {
      statusText = '暂无数据，点击刷新';
      statusStyle = theme.textStyles.body2.copyWith(
        color: theme.colors.onSurfaceSecondary,
      );
    }

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onPress: (studentId == null || studentId.isEmpty)
          ? _requireLogin
          : hasRoom && data != null
          ? () async {
              _trackServiceOpen('power');
              await Navigator.of(context).push(
                appRoute(
                  name: AppRouteNames.electricity,
                  builder: (_) => PowerQueryPage(
                    result: data,
                    roomId: roomId,
                    studentId: studentId,
                    preferencesStorage: ref.read(preferencesStorageProvider),
                  ),
                ),
              );
              // 返回后刷新卡片，使电费页内切换的单位立即同步。
              if (mounted) setState(() {});
            }
          : hasRoom && campusAvailable && !_manager.powerLoading
          ? _refreshPower
          : null,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    MiuixIcon(icon: PhosphorIconsRegular.lightning, size: 16),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '电费查询',
                      style: theme.textStyles.body2.copyWith(
                        color: theme.colors.onSurfaceSecondary,
                      ),
                    ),
                  ],
                ),
                if (statusText.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    statusText,
                    style: statusStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (_manager.powerLoading)
            const SizedBox(
              width: 18,
              height: 18,
              child: MiuixCircularProgressIndicator(size: 20),
            )
          else if (hasRoom && data != null)
            Icon(
              PhosphorIconsRegular.caretRight,
              color: theme.colors.onSurfaceSecondary,
            ),
        ],
      ),
    );
  }
}
