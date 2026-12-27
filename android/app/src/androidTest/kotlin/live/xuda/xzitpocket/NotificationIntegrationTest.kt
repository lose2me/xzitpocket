package live.xuda.xzitpocket

import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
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
        val window = if (preClass) NoticeWindow(NoticePhase.UPCOMING, cutoff) else null
        val key = CourseNotifications.key(alarm, window?.phase)
        assertTrue(manager.activeNotifications.none { it.id == key })
        try {
            assertTrue(
                CourseNotifications.show(context, alarm, style = LiveStyle(promote), window = window)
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
            if (preClass) {
                val refresh = Intent(context, ScheduleReceiver::class.java).setAction(LiveClock.UPDATE)
                ReminderTimers.schedule(context, refresh, key, Long.MAX_VALUE, wake = false)
            }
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
                assertEquals(label ?: "2分钟", notification.shortCriticalText)
                assertEquals(cutoff, notification.extras.getBundle("nexio.clock")?.getLong("end"))
                assertFalse(notification.extras.getBoolean(Notification.EXTRA_SHOW_WHEN))
                assertTrue(notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                    .toString().startsWith("2分钟后上课"))
                assertEquals(listOf("查看课表", "上课勿扰"), notification.actions.map { it.title.toString() })
                assertTrue(notification.flags and Notification.FLAG_ONGOING_EVENT != 0)
                assertTrue(
                    notification.extras.getBoolean(Notification.EXTRA_REQUEST_PROMOTED_ONGOING)
                )
                assertTrue(notification.timeoutAfter in 1L..120_000L)
            }
        }
    }

    @Test
    fun upcomingWithoutPromotionKeepsTheCountdownButCanBeDismissed() {
        withNotification(true, false, "A101") { notification, _ ->
            assertEquals("数学", notification.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
            assertTrue(notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                .toString().startsWith("2分钟后上课"))
            assertTrue(notification.timeoutAfter in 1L..120_000L)
            assertTrue(notification.flags and Notification.FLAG_AUTO_CANCEL != 0)
            assertEquals(0, notification.flags and Notification.FLAG_ONGOING_EVENT)
            if (Build.VERSION.SDK_INT >= 36) assertNull(notification.shortCriticalText)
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
