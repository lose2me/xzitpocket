package live.xuda.xzitpocket

import android.app.Notification
import android.app.NotificationManager
import android.os.Build
import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

/** Runs against NotificationManager, with unique IDs and immediate cleanup. */
class NotificationIntegrationTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val manager = context.getSystemService(NotificationManager::class.java)

    private fun withNotification(
        preClass: Boolean,
        promote: Boolean,
        short: String?,
        check: (Notification, Long) -> Unit,
    ) {
        assumeTrue(
            "Notification access is required on the test emulator",
            manager.areNotificationsEnabled(),
        )
        val now = System.currentTimeMillis()
        val cutoff = now + 120_000L
        val alarm =
            JSONObject()
                .put("identity", UUID.randomUUID().toString())
                .put("time", now)
                .put("kind", "next")
                .put("title", "2 分钟后上课 数学")
                .put("courseTitle", "数学")
                .put("criticalText", short)
                .put("body", "08:00–09:40 A101")
                .put("begins", cutoff)
                .put("end", cutoff + 6_000_000L)
        val key = CourseNotifications.alarmKey(alarm)
        assertTrue(manager.activeNotifications.none { it.id == key })
        try {
            assertTrue(
                CourseNotifications.show(context, alarm, promote = promote, preClass = preClass)
            )
            for (i in 0..100) {
                val notification =
                    manager.activeNotifications.firstOrNull { it.id == key }?.notification
                if (notification != null) {
                    check(notification, cutoff)
                    return
                }
                SystemClock.sleep(30)
            }
            fail("The system did not post the test notification")
        } finally {
            manager.cancel(key)
        }
    }

    @Test
    fun countdownOrShortLabelStopsAtTheClassStart() {
        assumeTrue(Build.VERSION.SDK_INT >= 36 && CourseNotifications.promotionAllowed(context))
        for (label in listOf("A101", null)) {
            withNotification(true, true, label) { notification, cutoff ->
                assertEquals(
                    "数学",
                    notification.extras.getCharSequence(Notification.EXTRA_TITLE).toString(),
                )
                assertEquals(label, notification.shortCriticalText)
                assertEquals(cutoff, notification.`when`)
                assertTrue(notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
                assertTrue(
                    notification.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN)
                )
                assertTrue(notification.flags and Notification.FLAG_ONGOING_EVENT != 0)
                assertTrue(
                    notification.extras.getBoolean(Notification.EXTRA_REQUEST_PROMOTED_ONGOING)
                )
                assertTrue(notification.timeoutAfter in 1L..120_000L)
            }
        }
    }

    @Test
    fun plainRemindersRemainDismissible() {
        withNotification(false, false, "A101") { notification, _ ->
            assertEquals(
                "2 分钟后上课 数学",
                notification.extras.getCharSequence(Notification.EXTRA_TITLE).toString(),
            )
            assertTrue(notification.flags and Notification.FLAG_AUTO_CANCEL != 0)
            assertFalse(notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
            if (Build.VERSION.SDK_INT >= 36) assertNull(notification.shortCriticalText)
        }
    }
}
