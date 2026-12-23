package live.xuda.xzitpocket

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test

class ReminderAccessTest {
    private val app: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun readsLiveStateWithoutRequestingAnyPermission() {
        val status = ReminderAccess.status(app)
        val manager = app.getSystemService(NotificationManager::class.java)
        val power = app.getSystemService(PowerManager::class.java)
        assertEquals(manager.areNotificationsEnabled(), status["notifications"])
        assertEquals(power.isIgnoringBatteryOptimizations(app.packageName), status["battery"])
        assertEquals(manager.isNotificationPolicyAccessGranted, status["dnd"])
        assertEquals(Build.VERSION.SDK_INT, status["androidApi"])
        if (Build.VERSION.SDK_INT >= 36) {
            assertEquals(manager.canPostPromotedNotifications(), status["promotion"])
        }
    }

    @Test
    fun onlyOpensSystemSettingsForTheCurrentApplication() {
        for (key in listOf("promotion", "precise", "battery", "autostart", "dnd", "notifications")) {
            val page = ReminderAccess.page(app, key)
            assertNotNull(key, page.resolveActivity(app.packageManager))
            when (page.action) {
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM ->
                    assertEquals(app.packageName, page.data?.schemeSpecificPart)
                Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS,
                Settings.ACTION_APP_NOTIFICATION_SETTINGS ->
                    assertEquals(app.packageName, page.getStringExtra(Settings.EXTRA_APP_PACKAGE))
                Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS -> assertEquals("battery", key)
                Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS -> assertEquals("dnd", key)
                else -> fail(key)
            }
        }
    }
}
