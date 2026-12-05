package com.haooz.chedule.viewmodel

import androidx.compose.runtime.Composable
import androidx.lifecycle.ViewModel

/**
 * ViewModel 工厂 —— 跨平台。
 *
 * 这一层不可省：`viewModel()` 在 iOS 上抛未实现异常，也不能换成每页自建的 `remember`，否则破坏 Activity 级实例共享。
 *
 * Android 通过 `viewModel()` 获取实例，原生宿主使用进程级单例。
 */
@Composable
expect fun courseViewModel(): CourseViewModel

@Composable
expect fun settingsViewModel(): SettingsViewModel

@Composable
expect fun scheduleViewModel(): ScheduleViewModel

/** 原生宿主的进程级 ViewModel 容器。 */
internal object ViewModelSingletonHolder {
    val course: CourseViewModel by lazy { CourseViewModel() }
    val settings: SettingsViewModel by lazy { SettingsViewModel() }
    val schedule: ScheduleViewModel by lazy { ScheduleViewModel() }
}
