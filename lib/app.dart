import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'constants/semester_config.dart';
import 'pages/home_page.dart';
import 'pages/timetable/timetable_page.dart';
import 'providers/app_settings_provider.dart';
import 'providers/config_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/schedule_provider.dart';
import 'providers/secondary_schedule_provider.dart';
import 'services/course_storage.dart';
import 'services/preferences_storage.dart';
import 'services/control_service.dart';
import 'services/talker.dart';
import 'services/tools_data_manager.dart';
import 'services/widget_service.dart';
import 'ui/app_feedback.dart';
import 'ui/app_routes.dart';
import 'ui/app_theme.dart';
import 'ui/update_prompt.dart';
import 'utils/app_version.dart';
import 'utils/snackbar_helper.dart';

class App extends ConsumerStatefulWidget {
  final CourseStorage courseStorage;

  const App({super.key, required this.courseStorage});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  double? _toastOpacity;
  bool _updatePromptRunning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybePromptUpdate());
      unawaited(_finishStartup());
    });
  }

  Future<void> _finishStartup() async {
    final prefs = ref.read(preferencesStorageProvider);
    ToolsDataManager.instance.initialize(prefs);
    await ControlService.instance.initialize();
    await _logoutIfUpgraded(prefs);
    if (!mounted) return;
    final studentId = prefs.getStudentId();
    if (ControlService.instance.serviceAvailable &&
        studentId != null &&
        studentId.isNotEmpty) {
      unawaited(
        ControlService.instance.syncAfterOaLogin(
          studentId: studentId,
          displayName: prefs.getStudentName() ?? '',
          collegeName: prefs.getCollegeName() ?? '',
          className: prefs.getClassName() ?? '',
        ),
      );
    }
    await WidgetService.init();
    if (!mounted) return;
    // Apply through the notifier: the first frame may already have read the
    // stored timetable, so changing Hive alone would leave that state stale.
    await _refreshSchoolCalendarAndWidget();
  }

  /// A new build invalidates account-scoped state (caches, timetable and the
  /// control session). Sign out once after an upgrade so the next login starts
  /// from a clean slate; fresh installs and downgrades keep the session.
  Future<void> _logoutIfUpgraded(PreferencesStorage prefs) async {
    try {
      final info = await PackageInfo.fromPlatform();
      final previous = prefs.getLastRunVersion();
      final loggedIn = (prefs.getStudentId() ?? '').isNotEmpty;
      await prefs.setLastRunVersion(info.version);
      if (!shouldLogoutAfterUpgrade(
        previous: previous,
        current: info.version,
        loggedIn: loggedIn,
      )) {
        return;
      }
      try {
        await ref.read(scheduleProvider.notifier).clearAll();
      } on WidgetSyncException catch (error) {
        talker.warning('升级退出登录时刷新小组件失败', error);
      }
      await ref.read(secondaryScheduleProvider.notifier).clear();
      await ref.read(configProvider.notifier).logout();
      ref.read(authProvider.notifier).reset();
      talker.info('检测到版本升级（$previous -> ${info.version}），已退出账号');
    } catch (error, stackTrace) {
      talker.warning('升级退出登录失败', error, stackTrace);
    }
  }

  /// Checks the test release channel once per app version and shows the update
  /// dialog at most once for that version. The profile page keeps showing the
  /// update card regardless.
  Future<void> _maybePromptUpdate() async {
    if (_updatePromptRunning || !mounted) return;
    _updatePromptRunning = true;
    try {
      final prefs = ref.read(preferencesStorageProvider);
      final info = await PackageInfo.fromPlatform();
      final cached = ControlService.instance.cachedRelease(prefs, info.version);
      final result = await ControlService.instance.checkForUpdateState(
        prefs: prefs,
      );
      final release = result.reachable ? result.release : cached;
      final dialogContext = _navigatorKey.currentContext;
      if (release == null || dialogContext == null || !dialogContext.mounted) {
        return;
      }
      if (prefs.getUpdatePromptedVersion() == release.latestVersion) return;
      final update = await showAppConfirmDialog(
        context: dialogContext,
        title: '发现新版本 ${release.latestVersion}',
        message: '当前版本 ${info.version}，是否前往更新？',
        confirmLabel: '去更新',
        cancelLabel: '稍后',
      );
      await prefs.setUpdatePromptedVersion(release.latestVersion);
      if (!update || !mounted) return;
      await _navigatorKey.currentState?.push(
        appRoute(
          name: AppRouteNames.appUpdate,
          builder: (_) =>
              AppUpdatePage(release: release, currentVersion: info.version),
        ),
      );
    } catch (error, stackTrace) {
      talker.warning('启动更新检查失败', error, stackTrace);
    } finally {
      _updatePromptRunning = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    // Delay to let the system apply the configuration change before
    // the native widget re-reads uiMode.
    unawaited(
      Future.delayed(const Duration(milliseconds: 500), () async {
        if (mounted) {
          try {
            await WidgetService.refreshWidget();
          } on WidgetSyncException catch (e) {
            talker.warning('Widget refresh skipped after theme change', e);
          }
        }
      }),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    talker.info(
      '[LIFECYCLE] ${state == AppLifecycleState.resumed ? '回到前台' : '进入后台'}\n${state.name}',
    );
    if (state == AppLifecycleState.resumed) {
      TimetablePage.globalKey.currentState?.refreshForResume();
      unawaited(ToolsDataManager.instance.checkCampusNetwork(force: true));
      unawaited(_refreshSchoolCalendarAndWidget());
      unawaited(ControlService.instance.track('foreground'));
      unawaited(_maybePromptUpdate());
      unawaited(_reconnectAndCheckAccount());
    }
  }

  /// 回到前台时先恢复与 control 的连接，再检查账号是否被封禁；被封禁就退出
  /// 登录，避免继续使用旧会话。
  Future<void> _reconnectAndCheckAccount() async {
    await ControlService.instance.reconnect();
    if (!mounted) return;
    final prefs = ref.read(preferencesStorageProvider);
    final studentId = prefs.getStudentId();
    if (studentId == null || studentId.isEmpty) return;
    final reason = await ControlService.instance.loginBlockReason(studentId);
    if (reason == null || !mounted) return;
    await ref.read(scheduleProvider.notifier).clearAll();
    await ref.read(secondaryScheduleProvider.notifier).clear();
    await ref.read(configProvider.notifier).logout();
    ref.read(authProvider.notifier).reset();
    if (!mounted) return;
    final overlayContext = _navigatorKey.currentState?.overlay?.context;
    if (overlayContext != null && overlayContext.mounted) {
      showAppSnackBar(overlayContext, reason, severity: ToastSeverity.error);
    }
  }

  Future<void> _refreshSchoolCalendarAndWidget() async {
    try {
      final prefs = ref.read(preferencesStorageProvider);
      final changed = await ControlService.instance
          .refreshSchoolCalendarIfChanged(prefs);
      if (changed) {
        if (!mounted) return;
        await ref.read(scheduleProvider.notifier).applyCloudAdjustments();
      }
    } catch (error, stackTrace) {
      talker.debug('回到前台时刷新校历失败，继续使用当前校历', error, stackTrace);
    }
    if (!mounted) return;
    await _syncWidgetsFromCache();
  }

  Future<void> _syncWidgetsFromCache() async {
    try {
      await WidgetService.updateWidget(
        courses: widget.courseStorage.getCourses(),
        semesterStart: semesterStartDate,
      );
    } on WidgetSyncException catch (e) {
      talker.warning('Widget sync on resume failed', e);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(configProvider.select((config) => config.studentId), (
      previous,
      next,
    ) {
      if ((next ?? '').isNotEmpty && previous != next) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_maybePromptUpdate());
        });
      }
    });
    final settings = ref.watch(appSettingsProvider);
    if (_toastOpacity != settings.toastOpacity) {
      _toastOpacity = settings.toastOpacity;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setAppToastOpacity(settings.toastOpacity);
      });
    }
    return AppView(
      navigatorKey: _navigatorKey,
      settings: settings,
      home: HomePage(key: HomePage.globalKey),
    );
  }
}
