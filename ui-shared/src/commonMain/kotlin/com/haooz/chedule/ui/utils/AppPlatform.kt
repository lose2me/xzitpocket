package com.haooz.chedule.ui.utils

/**
 * 当前运行平台。
 *
 * 平台分支使用 [currentAppPlatform] 或 [isIosPlatform]。
 */
enum class AppPlatform { Android, Ios, Ohos, Jvm }

expect fun currentAppPlatform(): AppPlatform

val isIosPlatform: Boolean get() = currentAppPlatform() == AppPlatform.Ios

val isAndroidPlatform: Boolean get() = currentAppPlatform() == AppPlatform.Android
