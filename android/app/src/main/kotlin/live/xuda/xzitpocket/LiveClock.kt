package live.xuda.xzitpocket

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.core.app.NotificationCompat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import org.json.JSONObject

internal fun remainingMinutes(end: Long, now: Long) = (end - now + 59_999L).coerceAtLeast(0L) / 60_000

internal fun courseProgress(start: Long, end: Long, now: Long): Int {
    if (end <= start) return 0
    return ((now - start).coerceIn(0L, end - start) * 100 / (end - start)).toInt()
}

/** Cosmetic updates use RTC, never RTC_WAKEUP. They do not reload the timetable,
 * rebuild widgets, or repost a notification the user has dismissed. */
internal object LiveClock {
    const val UPDATE = "live.xuda.xzitpocket.LIVE_CLOCK"
    private const val DATA = "nexio.clock"
    private val formatter = DateTimeFormatter.ofPattern("HH:mm")

    fun clock(time: Long): String =
        formatter.format(Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()))

    fun format(
        builder: NotificationCompat.Builder,
        alarm: JSONObject,
        labels: JSONObject,
        before: Boolean,
        start: Long,
        end: Long,
        now: Long,
        promoted: Boolean,
    ) {
        val line =
            if (before) labels.optString("lead", "%d分钟后上课｜%s")
            else labels.optString("progress", "%s下课｜还剩%d分钟")
        val data =
            Bundle().apply {
                putBoolean("before", before)
                putLong("start", start)
                putLong("end", end)
                putString("room", alarm.optString("room"))
                putString("text", line)
                putString("minutes", labels.optString("minutes", "%d分钟"))
                putBoolean("promoted", promoted)
                if (before) {
                    putString("critical", alarm.optString("criticalText"))
                    putLong("dismissal", alarm.optLong("end"))
                }
            }
        render(builder, data, now)
    }

    private fun render(builder: NotificationCompat.Builder, data: Bundle, now: Long) {
        val before = data.getBoolean("before")
        val end = data.getLong("end")
        val minutes = remainingMinutes(end, now).toString()
        val time = if (before) "${clock(end)} - ${clock(data.getLong("dismissal"))}" else clock(end)
        val line = data.getString("text", "").replace("%d", minutes).replace("%s", time)
        val room = data.getString("room", "")
        val details = if (room.isBlank()) line else "$line\n$room"
        builder.setContentText(if (before) null else details)
        if (before) {
            builder.setStyle(NotificationCompat.BigTextStyle().bigText(details))
        } else {
            builder.setCategory(NotificationCompat.CATEGORY_PROGRESS)
            builder.setStyle(
                NotificationCompat.ProgressStyle()
                    .addProgressSegment(NotificationCompat.ProgressStyle.Segment(100))
                    .setProgress(courseProgress(data.getLong("start"), end, now))
            )
        }
        if (data.getBoolean("promoted")) {
            val critical =
                data.getString("critical", "").ifBlank {
                    data.getString("minutes", "").replace("%d", minutes)
                }
            builder.setRequestPromotedOngoing(true).setShortCriticalText(critical)
        }
        data.putLong("updated", now)
        builder.extras.putBundle(DATA, data)
        builder.setOnlyAlertOnce(true).setTimeoutAfter(end - now)
    }

    fun schedule(context: Context, notice: Notification, key: Int, now: Long) {
        val end = notice.extras.getBundle(DATA)?.getLong("end") ?: return
        val next = end - (remainingMinutes(end, now) - 1) * 60_000L
        if (next >= end) return
        val update = Intent(context, ScheduleReceiver::class.java).setAction(UPDATE)
            .putExtra("id", key)
            .putExtra("at", next)
        ReminderTimers.schedule(context, update, key, next, wake = false)
    }

    fun refresh(context: Context, intent: Intent) {
        val key = intent.getIntExtra("id", 0)
        val manager = context.getSystemService(NotificationManager::class.java)
        val current = manager.activeNotifications.firstOrNull { it.id == key } ?: return
        val data = current.notification.extras.getBundle(DATA) ?: return
        val now = System.currentTimeMillis()
        if (data.getLong("updated") >= intent.getLongExtra("at", 0) || now >= data.getLong("end")) return
        val builder = NotificationCompat.Builder(context, current.notification)
        render(builder, data, now)
        val notice = builder.build()
        try {
            manager.notify(key, notice)
            schedule(context, notice, key, now)
        } catch (_: SecurityException) {
            // Notifications were disabled between reading and updating the card.
        }
    }
}
