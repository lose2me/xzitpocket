package live.xuda.xzitpocket

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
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
        val pending = goAsync()
        Planner.request(context, deliver = intent.action == Planner.TICK) { pending.finish() }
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

    fun request(context: Context, deliver: Boolean = false, done: (() -> Unit)? = null) {
        val c = context.applicationContext
        worker.execute {
            try {
                replan(c, deliver)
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
        replan(context, false, parsed)
    }

    fun exact(c: Context) =
        Build.VERSION.SDK_INT < 31 ||
            c.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

    private fun schedule(c: Context, time: Long) {
        val manager = c.getSystemService(AlarmManager::class.java)
        val alarm =
            PendingIntent.getBroadcast(
                c,
                7,
                Intent(c, ScheduleReceiver::class.java).setAction(TICK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        manager.cancel(alarm)
        if (time == Long.MAX_VALUE) return
        if (exact(c)) {
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, alarm)
                return
            } catch (_: SecurityException) {
                /* permission revoked while scheduling */
            }
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, alarm)
    }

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

    @Synchronized
    private fun replan(c: Context, deliver: Boolean, supplied: JSONObject? = null) {
        val root = supplied ?: snapshot(c)
        val now = System.currentTimeMillis()
        val prefs = c.getSharedPreferences("planner", Context.MODE_PRIVATE)
        val last = prefs.getLong("delivered", now)
        val settings = root.optJSONObject("settings") ?: JSONObject()
        val enabled = settings.optBoolean("enabled")
        val labels = root.optJSONObject("widget")?.optJSONObject("labels") ?: JSONObject()
        val dnd = enabled && settings.optBoolean("dnd")
        val activeIds = mutableSetOf<String>()
        val previous = prefs.getStringSet("live", emptySet()).orEmpty()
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
        ClassFocus.apply(c, dnd, focusUntil, settings.optInt("focusMode"))
        val promote =
            enabled &&
                settings.optBoolean("activity", true) &&
                CourseNotifications.promotionAllowed(c)
        for (alarm in alarms.records()) {
            val at = alarm.getLong("time")
            if (at > now) {
                next = minOf(next, at)
                continue
            }
            val kind = alarm.optString("kind")
            val begins = alarm.optLong("begins")
            val early = preClassActive(promote, kind, at, begins, now)
            val end = if (early) begins else alarm.optLong("end")
            if (kind == "live" || early) {
                if (end <= now) continue
                val id = CourseNotifications.alarmKey(alarm).toString()
                activeIds.add(id)
                if (id !in previous || deliver || supplied != null)
                    CourseNotifications.show(
                        c,
                        alarm,
                        promote = promote,
                        preClass = early,
                        labels = labels,
                    )
                next = minOf(next, end)
            } else if (
                at > last &&
                    (now - at < 12 * 60000L || alarm.optLong("begins") > now) &&
                    (end == 0L || end > now)
            ) {
                CourseNotifications.show(c, alarm, labels = labels)
            }
        }
        val manager = c.getSystemService(NotificationManager::class.java)
        (previous - activeIds).forEach { it.toIntOrNull()?.let(manager::cancel) }
        prefs.edit().putLong("delivered", now).putStringSet("live", activeIds).apply()
        schedule(c, next)
    }
}
