package com.haooz.chedule.ui.activities.oobe

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/**
 * Skiko 后端（桌面 / iOS / 鸿蒙）共用 actual：光场走 commonMain 的 SKSL 实现；
 * ROM 卡片参数仅 Android 存在，此处使用默认样式。
 */
@Composable
internal actual fun PlatformHyperOSWelcomeBackdrop(
    state: HyperOSBackdropState,
    modifier: Modifier,
    active: Boolean,
) = HyperOSWelcomeBackdropSkia(state, modifier, active)

@Composable
internal actual fun rememberHyperOSCardSpec(): HyperOSCardSpec? = null
