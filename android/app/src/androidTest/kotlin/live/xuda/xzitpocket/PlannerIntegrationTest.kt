package live.xuda.xzitpocket

import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

class PlannerIntegrationTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val now = System.currentTimeMillis()

    private fun course(name: String) =
        JSONObject()
            .put("identity", UUID.randomUUID().toString())
            .put("time", now - 60_000L)
            .put("begins", now - 60_000L)
            .put("end", now + 50_000L)
            .put("kind", "live")
            .put("body", "A101")
            .put("title", name)

    private fun id(course: JSONObject) = CourseNotifications.key(course, NoticePhase.IN_CLASS)

    private fun visible(course: JSONObject): String? =
        manager.activeNotifications.firstOrNull { it.id == id(course) }
            ?.notification?.extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString()

    private fun awaitTitle(course: JSONObject, title: String?) {
        for (i in 0..100) {
            if (visible(course) == title) return
            SystemClock.sleep(30)
        }
        assertEquals(title, visible(course))
    }

    private fun withCourses(test: (JSONObject, JSONObject, JSONObject) -> Unit) {
        assumeTrue(manager.areNotificationsEnabled())
        val old = Planner.snapshot(context).toString()
        val a = course("物理")
        val b = course("生物")
        val plan =
            JSONObject()
                .put("settings", JSONObject().put("enabled", true).put("activity", false))
                .put("alarms", JSONArray().put(a).put(b))
        try {
            Planner.save(context, plan.toString())
            awaitTitle(a, "物理")
            awaitTitle(b, "生物")
            test(plan, a, b)
        } finally {
            Planner.save(context, old)
            manager.cancel(id(a))
            manager.cancel(id(b))
        }
    }

    @Test
    fun refreshEditsOnlyVisibleClassesAndManualRepostStillWorks() = withCourses { plan, a, b ->
        manager.cancel(id(a))
        awaitTitle(a, null)
        b.put("title", "细胞生物学")
        Planner.save(context, plan.toString())
        awaitTitle(b, "细胞生物学")
        assertNull(visible(a))
        val request = JSONObject().put("alarms", JSONArray().put(a))
        assertEquals(1, CourseNotifications.repostLive(context, request))
        awaitTitle(a, "物理")
    }

    @Test
    fun bootRecreatesActiveNoticesWhenTheSystemHasClearedThem() = withCourses { _, a, b ->
        manager.cancel(id(a))
        manager.cancel(id(b))
        awaitTitle(a, null)
        awaitTitle(b, null)
        val done = CountDownLatch(1)
        Planner.request(context, Intent(Intent.ACTION_BOOT_COMPLETED), done::countDown)
        assertTrue(done.await(5, TimeUnit.SECONDS))
        awaitTitle(a, "物理")
        awaitTitle(b, "生物")
    }
}
