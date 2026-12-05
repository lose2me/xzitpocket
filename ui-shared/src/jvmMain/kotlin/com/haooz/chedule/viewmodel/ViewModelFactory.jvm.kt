package com.haooz.chedule.viewmodel

import androidx.compose.runtime.Composable
import androidx.lifecycle.viewmodel.compose.viewModel

/** JVM 界面测试可通过 LocalViewModelStoreOwner 提供作用域。 */
@Composable
actual fun courseViewModel(): CourseViewModel = viewModel()

@Composable
actual fun settingsViewModel(): SettingsViewModel = viewModel()

@Composable
actual fun scheduleViewModel(): ScheduleViewModel = viewModel()
