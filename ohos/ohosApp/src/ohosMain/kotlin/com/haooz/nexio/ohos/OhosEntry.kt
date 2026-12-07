package com.haooz.nexio.ohos

import com.haooz.chedule.data.platform.AppInfo
import com.haooz.chedule.data.platform.XzitControlReporting

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.window.ComposeArkUIViewController
import com.haooz.chedule.data.WallpaperStore
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.PrivacyConsent
import com.haooz.chedule.data.platform.ScheduleEffects
import com.haooz.chedule.ui.activities.main.CourseScheduleApp
import com.haooz.chedule.ui.activities.today.TodayAssistantCard
import com.haooz.chedule.ui.activities.weather.CampusWeatherRefresh
import com.haooz.chedule.ui.navigation.AppNavHost
import com.haooz.chedule.ui.navigation.AppRoute
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.ui.navigation.LocalAppRouter
import com.haooz.chedule.ui.navigation.MainLayerTransition
import com.haooz.chedule.ui.navigation.rememberNavTransitionState
import com.haooz.chedule.ui.theme.CourseScheduleTheme
import kotlin.experimental.ExperimentalNativeApi
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.flow.MutableStateFlow
import platform.ArkTS.ArkTS_Napi_NativeModule.napi_env
import platform.ArkTS.ArkTS_Napi_NativeModule.napi_value
import com.haooz.nexioui.navigationback.BackDispatcher

/**
 * 鸿蒙侧唯一的 Compose 实例 —— 结构逐字对应安卓的 `MainActivity.setContent`。
 *
 * 主界面、顶栏、底栏、子页顶栏、弹窗、设置页全部由 `:ui-shared` 的 Compose 画；
 * ArkUI 只负责挂一个 XComponent 与它盖不住的原生页面（系统 Web、文件选择器等）。
 */
private val sharedRouter = AppRouter()
private val weatherForeground = MutableStateFlow(false)
private val campusCredentialsInstalled by lazy { CampusAccount.install(OhosCampusCredentialStore) }

@CName("XzitSetWeatherForeground")
fun setWeatherForeground(foreground: Boolean) {
    weatherForeground.value = foreground
}

/**
 * 主界面实例。函数名与签名必须与 `@cpf-kmp-cmp/compose` HAR 的约定一致。
 *
 * `ComposeArkUIViewController(env, content)` 来自 `androidx.compose.ui.window`（OH 分支新增）。
 */
@OptIn(ExperimentalNativeApi::class, ExperimentalForeignApi::class)
@CName("MainArkUIViewController")
fun MainArkUIViewController(env: napi_env): napi_value {
    installPlatformBackends()
    return ComposeArkUIViewController(env) { OhosRoot() }
}

/**
 * 系统返回键的唯一入口。
 *
 * 先交给 Compose 的弹窗 / 抽屉 / 动画页（[BackDispatcher]），无层消费才出栈；都返回 false 时 ArkTS 的 `onBackPress` 返回 false，走系统默认行为。
 * 鸿蒙 target 上 `rememberNavigationBack` 拿不到系统手势，须由 ArkTS 转发；ArkTS 与 Compose 主线程同线程，直接改 snapshot list 安全。
 */
@CName("NexioOnBackPressed")
fun NexioOnBackPressed(): Boolean {
    if (BackDispatcher.dispatch()) return true
    return sharedRouter.popBack()
}

@CName("XzitControlForeground")
fun ohosControlForeground() {
    XzitControlReporting.foreground()
}

/**
 * 根组合：主界面、首启引导和子页叠加层都在同一个 Compose 实例里。
 *
 * 顶栏/底栏不再由 ArkUI 接管，因此不需要拆成两个 XComponent；
 * 子页与主界面的 z 序、转场、玻璃采样都与安卓同构。
 */
@Composable
private fun OhosRoot() {
    installPlatformStorage()
    // 平台副作用出口：课程/课表变更后重排提醒、刷新桌面卡片（与安卓同构）
    remember { ScheduleEffects.init(OhosScheduleEffects) }
    LaunchedEffect(Unit) {
        // 冷启动对账：给通知权限状态播种，并补齐未来一周的代理提醒
        ReminderBridge.queryNotification()
        OhosCourseReminder.reconcile()
        OhosWidgetSnapshot.refresh()
    }
    // 恢复已有的隐私同意记录，供上报判断。
    remember { PrivacyConsent.refresh() }
    val privacyAgreed by PrivacyConsent.consented.collectAsState()
    LaunchedEffect(privacyAgreed) {
        if (privacyAgreed) XzitControlReporting.foreground()
    }
    CourseScheduleTheme {
        CompositionLocalProvider(LocalAppRouter provides sharedRouter) {
            val account by CampusAccount.credentials.collectAsState()
            val signedIn = account != null
            val foreground by weatherForeground.collectAsState()
            CampusWeatherRefresh(foreground)
            // 主界面被推走的那段视差：进度由 AppNavHost 写，这里逐帧读
            val mainTransition = rememberNavTransitionState(
                initialValue = if (signedIn && sharedRouter.hasOverlay) 1f else 0f,
            )
            LaunchedEffect(signedIn) {
                if (!signedIn) {
                    sharedRouter.clear()
                    mainTransition.snapTo(0f)
                }
            }
            Box(Modifier.fillMaxSize()) {
                MainLayerTransition(mainTransition) {
                    CourseScheduleApp(
                        // 选壁纸入口：系统选图器只能由 ArkTS 起，桥在 ohosSharedCore 里
                        onPickWallpaperImage = PlatformWallpaperPicker,
                        todayAssistantCard = { data ->
                            TodayAssistantCard(
                                courses = data.courses,
                                tomorrowCourses = data.tomorrowCourses,
                                sectionTimes = data.sectionTimes,
                                morningSections = data.morningSections,
                                afternoonSections = data.afternoonSections,
                                showClassroom = data.showClassroom,
                                showTeacher = data.showTeacher,
                                surfaceOpacity = data.surfaceOpacity,
                                onOpenWeather = { sharedRouter.navigate(AppRoute.Weather) },
                            )
                        },
                        // 鸿蒙没有应用内更新通道（应用市场分发），隐藏更新入口（同 iOS）
                        showUpdateSettings = false,
                    )
                }
                // 子页叠加层：设置、导入导出、文档页等（就地渲染，与安卓同一套转场）
                if (signedIn) {
                    AppNavHost(
                        router = sharedRouter,
                        mainTransition = mainTransition,
                    ) { _, route ->
                        OhosRouteContent(sharedRouter, route)
                    }
                }
            }
        }
    }
}

private fun installPlatformBackends() {
    if (!OhosEnv.isReady) return
    AppInfo.init(OhosEnv.appVersion)
    campusCredentialsInstalled
    XzitControlReporting.install(OhosControlIdentity)
    if (WallpaperStore.backend == null) {
        val backend = OhosWallpaperBackend()
        WallpaperStore.backend = backend
        WallpaperStore.synchronousLoader = { backend.loadNow() }
    }
    // Rust 像素算子：柔光玻璃金字塔 + 壁纸测光（与 Android / iOS / 桌面同一份 crate）
    com.haooz.softglass.glass.SoftGlassBackdropAccelerator.pyramidBuilder =
        { pixels, width, height, levelCount, blurRadius ->
            OhosNativePixels.buildPyramid(pixels, width, height, levelCount, blurRadius)
        }
    WallpaperStore.lightnessSampler = { image -> OhosNativePixels.measureLightness(image) }
}
