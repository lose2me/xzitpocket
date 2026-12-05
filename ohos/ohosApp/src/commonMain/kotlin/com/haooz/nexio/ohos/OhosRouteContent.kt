package com.haooz.nexio.ohos

import com.haooz.chedule.ui.activities.campus.CampusRoute
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.ScheduleEffects
import com.haooz.chedule.i18n.ChromeStr
import com.haooz.chedule.ui.activities.ReminderPermissionRow
import com.haooz.chedule.ui.activities.ScheduleDataManageMode
import com.haooz.chedule.ui.navigation.AboutRoute
import com.haooz.chedule.ui.navigation.AppRoute
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.ui.navigation.BackupAndMigrationRoute
import com.haooz.chedule.ui.navigation.BackupCenterRoute
import com.haooz.chedule.ui.navigation.ChangelogRoute
import com.haooz.chedule.ui.navigation.CourseManageRoute
import com.haooz.chedule.ui.navigation.CourseReminderRoute
import com.haooz.chedule.ui.navigation.CourseTimeSettingsRoute
import com.haooz.chedule.ui.navigation.HolidaySettingsRoute
import com.haooz.chedule.ui.navigation.LicenseRoute
import com.haooz.chedule.ui.navigation.PreferenceSettingsRoute
import com.haooz.chedule.ui.navigation.PrivacyPolicyRoute
import com.haooz.chedule.ui.navigation.ScheduleSettingsRoute
import com.haooz.chedule.ui.navigation.SettingsRoute
import com.haooz.chedule.ui.navigation.ControlReleaseInfoRoute
import com.haooz.chedule.ui.navigation.WeatherRoute
import com.haooz.chedule.ui.navigation.WidgetIntroRoute
import com.haooz.chedule.uishared.resources.Res
import com.haooz.chedule.uishared.resources.about_app_icon
import org.jetbrains.compose.resources.imageResource

/** 鸿蒙没有这四类系统设置：精确闹钟授权、电池优化白名单、免打扰访问、自启动管理。 */
private val OhosHiddenReminderPermissionRows = setOf(
    ReminderPermissionRow.EXACT_ALARM,
    ReminderPermissionRow.BATTERY_OPTIMIZATION,
    ReminderPermissionRow.DND,
    ReminderPermissionRow.AUTOSTART,
)

/**
 * 鸿蒙端的子页路由表。
 *
 * `AppRoute` 共享，但「路由 → 页面 + 平台能力注入」与平台相关，故各平台一份（Android / iOS / 此处）。
 * 本文件名不能叫 `AppRouteContent.kt`：Android 同包已有同名文件，会生成相同的 facade 类 `AppRouteContentKt`。
 * 多数页面直接调共享 `XxxRoute(router)`（平台能力参数有 Noop 默认值）。
 */
@Composable
fun OhosRouteContent(router: AppRouter, route: AppRoute) {
    when (route) {
        is AppRoute.Campus -> CampusRoute(router, route, pickImage = ::pickCampusRepairPhoto)
        // 鸿蒙没有应用内更新通道（应用市场分发），隐藏「更新」入口（同 iOS）
        AppRoute.Settings -> SettingsRoute(
            router = router,
            showUpdateSettings = false,
            // 鸿蒙的卡片由 ArkTS 渲染，引导页只保留三页预览与添加引导（自定义/边距已隐藏）
            showWidgetEntry = true,
        )
        AppRoute.ScheduleSettings -> ScheduleSettingsRoute(router = router)
        AppRoute.About -> AboutRoute(
            router = router,
            appVersion = ohosAppVersion().ifBlank { ChromeStr.unknownVersion() },
            appName = ohosAppName().ifBlank { ChromeStr.appName() },
            // 与桌面图标同一张图（共享 composeResources）；原图是方形，展示时裁圆角
            appIcon = imageResource(Res.drawable.about_app_icon),
            appIconShape = RoundedCornerShape(24.dp),
            onExitApp = { ohosExitApp() },
        )
        AppRoute.Weather -> WeatherRoute(router)
        AppRoute.Changelog -> ChangelogRoute(router)
        AppRoute.License -> LicenseRoute(router)
        AppRoute.PrivacyPolicy -> PrivacyPolicyRoute(router)
        // 鸿蒙没有预测性返回动画 / 最近任务隐藏 / 系统动态取色，三项直接隐藏
        AppRoute.PreferenceSettings -> PreferenceSettingsRoute(
            router = router,
            showPredictiveBackAnimation = false,
            showHideFromRecents = false,
            showMonetColor = false,
        )
        AppRoute.UpdateSettings -> ControlReleaseInfoRoute(router)
        AppRoute.WidgetIntro -> WidgetIntroRoute(
            router = router,
            // 卡片外观在 ArkTS 卡片里，这份 Compose 预览改不了它 → 隐藏自定义与边距选项
            showCustomizeEntry = false,
            showPaddingSelector = false,
            guideText = ChromeStr.widgetGuideHarmony(),
            onRequestWidgetRefresh = { ScheduleEffects.refreshWidgets() },
        )
        // 鸿蒙的提醒能力走普通通知 + ArkTS 桥（见 OhosReminderController）
        AppRoute.CourseReminder -> CourseReminderRoute(
            router = router,
            reminderController = remember { createReminderController() },
            hiddenPermissionRows = OhosHiddenReminderPermissionRows,
        )
        AppRoute.HolidaySettings -> HolidaySettingsRoute(router = router)
        AppRoute.CourseTimeSettings -> CourseTimeSettingsRoute(router = router)
        AppRoute.CourseManage -> CourseManageRoute(router = router)

        AppRoute.ImportExport -> {
            val calendarSyncAction = rememberOhosCalendarSyncAction()
            BackupAndMigrationRoute(
                router = router,
                mode = ScheduleDataManageMode.Import,
                switchableModes = listOf(ScheduleDataManageMode.Import, ScheduleDataManageMode.Export),
                scheduleFileController = remember { createScheduleFileController() },
                onSyncToCalendar = calendarSyncAction,
                // 手环与安卓手表推送尚未接鸿蒙能力，先不展示入口
                showCalendarSync = true,
                showWearableExport = false,
                showWatchExport = false,
                // 默认停在导入 tab
            )
        }

        AppRoute.ScheduleBackup ->
            BackupCenterRoute(
                router = router,
                backupFileController = remember { createBackupFileController() },
            )


    }
}
