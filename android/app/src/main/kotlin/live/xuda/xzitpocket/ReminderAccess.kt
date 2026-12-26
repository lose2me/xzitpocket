package live.xuda.xzitpocket

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings

internal object ReminderAccess {
    fun status(context: Context): Map<String, Any> {
        val manager = context.getSystemService(NotificationManager::class.java)
        val power = context.getSystemService(PowerManager::class.java)
        val api = Build.VERSION.SDK_INT
        return mapOf(
            "notifications" to manager.areNotificationsEnabled(),
            "androidApi" to api,
            "precise" to Planner.exact(context),
            "battery" to power.isIgnoringBatteryOptimizations(context.packageName),
            "dnd" to manager.isNotificationPolicyAccessGranted,
            "promotion" to CourseNotifications.promotionAllowed(context),
            "superIsland" to SuperIsland.supported,
        )
    }

    fun page(context: Context, key: String): Intent {
        val name = context.packageName
        val uri = Uri.fromParts("package", name, null)
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri)
        val page =
            when (key) {
                "battery" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                "autostart" -> return details
                "precise" ->
                    if (Build.VERSION.SDK_INT >= 31)
                        Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, uri)
                    else return details
                "dnd" -> Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                else -> {
                    val promotion = key == "promotion" && Build.VERSION.SDK_INT >= 36
                    val action =
                        if (promotion) Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS
                        else Settings.ACTION_APP_NOTIFICATION_SETTINGS
                    Intent(action).putExtra(Settings.EXTRA_APP_PACKAGE, name)
                }
            }
        return if (page.resolveActivity(context.packageManager) != null) page else details
    }
}
