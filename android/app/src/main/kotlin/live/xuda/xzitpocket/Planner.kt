package live.xuda.xzitpocket

import android.app.AlarmManager
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.AtomicFile
import java.io.File
import java.lang.ref.SoftReference
import java.util.concurrent.Executors
import org.json.JSONArray
import org.json.JSONObject

internal fun JSONArray.records(): Sequence<JSONObject> =
    (0 until length()).asSequence().mapNotNull { optJSONObject(it) }

class ScheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Planner.TICK,
            LiveClock.UPDATE,
            FocusAction.TOGGLE,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> Unit
            else -> return
        }
        val pending = goAsync()
        Planner.request(context, intent) { pending.finish() }
    }
}

/**
 * A single alarm tracks the next boundary. Refreshes are idempotent even when the process is
 * restarted by a widget, alarm, or device reboot.
 */
internal object Planner {
    const val TICK = "live.xuda.xzitpocket.TICK"
    private val worker = Executors.newSingleThreadExecutor()

    private fun storage(c: Context) = AtomicFile(File(c.noBackupFilesDir, "schedule-events.json"))

    fun request(context: Context, intent: Intent? = null, done: (() -> Unit)? = null) {
        val c = context.applicationContext
        worker.execute {
            try {
                when (intent?.action) {
                    LiveClock.UPDATE -> synchronized(this) {
                        LiveClock.refresh(c, intent)
                    }
                    FocusAction.TOGGLE, Intent.ACTION_BOOT_COMPLETED -> replan(c, action = intent)
                    else -> replan(c)
                }
            } finally {
                done?.invoke()
            }
        }
    }

    @Synchronized
    fun save(context: Context, source: String) {
        val parsed = JSONObject(source)
        val store = storage(context)
        val out = store.startWrite()
        try {
            out.write(source.toByteArray(Charsets.UTF_8))
            store.finishWrite(out)
        } catch (e: Exception) {
            store.failWrite(out)
            throw e
        }
        cached = SoftReference(parsed)
        replan(context, supplied = parsed)
    }

    fun exact(c: Context) =
        Build.VERSION.SDK_INT < 31 ||
            c.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

    // Several queries often arrive together. All writers run under this same
    // monitor and publish an immutable snapshot only after the atomic write.
    private var cached: SoftReference<JSONObject>? = null

    @Synchronized
    fun snapshot(c: Context): JSONObject {
        cached?.get()?.let {
            return it
        }
        return try {
            JSONObject(String(storage(c).readFully(), Charsets.UTF_8)).also {
                cached = SoftReference(it)
            }
        } catch (_: Exception) {
            JSONObject()
        }
    }

    fun test(context: Context, request: JSONObject): Boolean = replan(context, test = request)

    @Synchronized
    private fun replan(
        c: Context,
        supplied: JSONObject? = null,
        action: Intent? = null,
        test: JSONObject? = null,
    ): Boolean {
        val root = supplied ?: snapshot(c)
        val now = System.currentTimeMillis()
        val prefs = c.getSharedPreferences("planner", Context.MODE_PRIVATE)
        val last = prefs.getLong("delivered", now)
        val settings = root.optJSONObject("settings") ?: JSONObject()
        val enabled = settings.optBoolean("enabled")
        val labels = root.optJSONObject("widget")?.optJSONObject("labels") ?: JSONObject()
        val dnd = enabled && settings.optBoolean("dnd")
        val manager = c.getSystemService(NotificationManager::class.java)
        val activeIds = mutableSetOf<String>()
        val previous = prefs.getStringSet("live", emptySet()).orEmpty()
        // A foreground sync may edit a visible class, but shouldn't undo a dismissal.
        // On boot the OS has cleared notifications while the plan survives.
        val refresh =
            when {
                action?.action == Intent.ACTION_BOOT_COMPLETED -> previous
                supplied == null || previous.isEmpty() -> emptySet()
                else -> manager.activeNotifications.mapTo(mutableSetOf()) { it.id.toString() }
            }
        val alarms = root.optJSONArray("alarms") ?: JSONArray()
        val events = root.optJSONArray("events") ?: JSONArray()
        val shared = CourseProvider.enabled(c)
        val widgets = CourseWidgets.update(c, root)
        val days = WidgetDay.from(root.optJSONObject("widget"), now)
        var next = if (widgets || shared) days.next else Long.MAX_VALUE
        if (shared) {
            val date =
                root
                    .optJSONObject("courseQuery")
                    ?.optJSONObject("dates")
                    ?.optJSONObject(days.date.toString())
            val at = date?.optLong("tomorrowAt") ?: 0
            if (at > now) next = minOf(next, at)
            CourseProvider.changed(c)
        }
        val demo = test ?: prefs.getString("demo", null)?.let(::JSONObject)
        var focusUntil = 0L
        for (event in events.records()) {
            val begin = event.optLong("begin")
            val end = event.optLong("end")
            if (end <= now || !widgets && (event.optBoolean("agenda") || !dnd && !shared)) continue
            if (dnd && begin <= now && event.optBoolean("course")) {
                focusUntil = maxOf(focusUntil, end)
            }
            if (begin > now) next = minOf(next, begin)
            next = minOf(next, end)
        }
        if (dnd && demo != null && now in demo.optLong("begins") until demo.optLong("end")) {
            focusUntil = maxOf(focusUntil, demo.optLong("end"))
        }
        next = minOf(next, FocusAction.update(c, prefs, settings, labels, focusUntil, now, action))
        val style =
            CourseNotifications.style(c, settings, enabled && settings.optBoolean("activity", true))
        fun publish(
            alarm: JSONObject,
            window: NoticeWindow,
            demo: Boolean = false,
        ): Boolean {
            val id = CourseNotifications.key(alarm, window.phase, demo).toString()
            next = minOf(next, window.until)
            val changed = if (demo) test != null else id in refresh
            if (changed || id !in previous) {
                val appearance =
                    if (demo) CourseNotifications.style(c, alarm, alarm.optBoolean("activity", true))
                    else style
                val strings = if (demo) alarm.getJSONObject("labels") else labels
                if (!CourseNotifications.show(c, alarm, demo, appearance, window, strings)) return false
            }
            activeIds.add(id)
            return true
        }
        var testSent = false
        val editor = prefs.edit()
        if (demo != null) {
            val begins = demo.getLong("begins")
            val end = demo.getLong("end")
            val at = demo.getLong("time")
            val progress = demo.getLong("progress")
            val inClass = demo.getBoolean("inClass")
            val window =
                if (inClass && now >= progress && now < end) NoticeWindow(NoticePhase.IN_CLASS, end)
                else courseWindow("next", at, begins, end, now, true, inClass)
            if (window != null) testSent = publish(demo, window, true)
            val pending = inClass && now in begins until progress
            if (pending) next = minOf(next, progress)
            if (test != null && testSent) editor.putString("demo", test.toString())
            if (!testSent && !pending && (!dnd || now !in begins until end)) editor.remove("demo")
        }
        // ReminderPlan sorts by trigger. Nothing beyond the first future alarm can fire yet.
        for (alarm in alarms.records()) {
            val at = alarm.getLong("time")
            if (at > now) {
                next = minOf(next, at)
                break
            }
            val begins = alarm.optLong("begins")
            val end = alarm.optLong("end")
            val window = courseWindow(
                alarm.optString("kind"), at, begins, end, now, style.ongoing,
                settings.optBoolean("inClass", true),
            )
            if (window != null) {
                publish(alarm, window)
            } else if (
                at > last &&
                    (now - at < 12 * 60000L || begins > now) &&
                    (end == 0L || end > now)
            ) {
                CourseNotifications.show(c, alarm, labels = labels)
            }
        }
        (previous - activeIds).forEach { it.toIntOrNull()?.let(manager::cancel) }
        editor.putLong("delivered", now).putStringSet("live", activeIds).apply()
        val tick = Intent(c, ScheduleReceiver::class.java).setAction(TICK)
        ReminderTimers.schedule(c, tick, 7, next, wake = true)
        return testSent
    }
}
