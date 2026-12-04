package com.haooz.chedule.ui.navigation

import androidx.compose.runtime.Composable
import com.haooz.chedule.i18n.ChromeStr
import com.haooz.chedule.ui.activities.ChangelogScreen
import com.haooz.chedule.ui.components.DocumentPageScaffold

/** Shows release notes on platforms and builds that cannot install the APK. */
@Composable
fun ControlReleaseInfoRoute(router: AppRouter) {
    DocumentPageScaffold(title = ChromeStr.updateSettingsTitle(), onBack = { router.popBack() }) { scrollBehavior, _ ->
        ChangelogScreen(scrollBehavior)
    }
}
