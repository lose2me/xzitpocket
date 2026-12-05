package com.haooz.chedule.ui.navigation

import androidx.compose.runtime.Composable
import com.haooz.chedule.data.platform.AppInfo
import com.haooz.chedule.data.platform.NoopUpdateController
import com.haooz.chedule.data.platform.UpdateController
import com.haooz.chedule.data.platform.UpdateRelease
import com.haooz.chedule.data.platform.XzitControl

@Composable
fun ControlReleaseInfoRoute(router: AppRouter) {
    UpdateSettingsRoute(router, updateController = ControlReleaseInfoController)
}

private object ControlReleaseInfoController : UpdateController by NoopUpdateController {
    override val currentVersion: String get() = AppInfo.version

    override suspend fun checkForUpdate(): Pair<Boolean, UpdateRelease?> =
        false to XzitControl.fetchRelease()
}
