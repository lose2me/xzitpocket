package live.xuda.xzitpocket

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONObject

internal class LiveStyle(val promote: Boolean, val island: JSONObject? = null) {
    val ongoing get() = promote || island != null
}

internal object CourseNotifications {
    fun style(context: Context, config: JSONObject, activity: Boolean): LiveStyle {
        if (!activity) return LiveStyle(false)
        val island = config.optJSONObject("superIsland")?.takeIf { SuperIsland.supported }
        return LiveStyle(promotionAllowed(context), island)
    }

    private const val ALERT = "schedule.alert"
    private const val LIVE = "schedule.live"
    private const val DEMO = 3011

    fun open(context: Context, page: String, key: Int): PendingIntent {
        val intent =
            Intent(context, MainActivity::class.java)
                .setAction("${context.packageName}.OPEN.$page")
                .setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra("target", page)
        return PendingIntent.getActivity(
            context,
            key,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun manager(context: Context, labels: JSONObject): NotificationManager {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannels(
            listOf(
                NotificationChannel(
                    ALERT,
                    labels.optString("alertChannel", "课程与日程提醒"),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
                NotificationChannel(
                        LIVE,
                        labels.optString("liveChannel", "课中提醒"),
                        NotificationManager.IMPORTANCE_LOW,
                    )
                    .apply {
                        setShowBadge(false)
                    },
            )
        )
        return manager
    }

    fun show(
        context: Context,
        alarm: JSONObject,
        demo: Boolean = false,
        style: LiveStyle = LiveStyle(false),
        preClass: Boolean = false,
        labels: JSONObject = JSONObject(),
    ): Boolean {
        val manager = manager(context, labels)
        if (!manager.areNotificationsEnabled()) return false
        val live = alarm.optString("kind") == "live"
        val begins = alarm.optLong("begins")
        val end = if (preClass) begins else alarm.optLong("end")
        val key = if (demo) DEMO else alarmKey(alarm)
        val now = System.currentTimeMillis()
        val ongoing = (live || preClass) && style.ongoing
        if ((live || preClass) && end <= now) return false
        val title =
            if (preClass) alarm.optString("courseTitle", alarm.optString("title"))
            else
                leadTimeTitle(
                    begins,
                    now,
                    alarm.optString("leadTitle"),
                    alarm.optString("startsTitle"),
                    alarm.optString("title"),
                ) ?: return false
        val body = alarm.optString("body")
        val channel = if (live) LIVE else ALERT
        if (
            manager.getNotificationChannel(channel)?.importance ==
                NotificationManager.IMPORTANCE_NONE
        )
            return false
        val builder =
            NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_schedule)
                .setColor(alarm.optLong("color", 0xff3482ff).toInt())
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setContentTitle(title)
                .setContentText(body)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setContentIntent(open(context, alarm.optString("target", "today"), key))
                .setOnlyAlertOnce(true)
                .setAutoCancel(!ongoing)
        if (ongoing) {
            // SystemUI owns the timer. A static short label, if selected, has
            // priority on the status chip but leaves the card timer running.
            style.island?.let {
                builder.addExtras(SuperIsland.extras(context, it, alarm, preClass, now, end))
            }
            if (style.promote) {
                alarm
                    .optString("criticalText")
                    .takeIf { it.isNotBlank() }
                    ?.let(builder::setShortCriticalText)
            }
            builder
                .setOngoing(true)
                .setRequestPromotedOngoing(style.promote)
                .setWhen(end)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setShowWhen(true)
                .setTimeoutAfter(end - now)
        } else {
            builder.setStyle(NotificationCompat.BigTextStyle().bigText(body))
            val expires = if (live) end else begins
            if (expires > now) builder.setTimeoutAfter(expires - now)
        }
        return try {
            manager.notify(key, builder.build())
            true
        } catch (_: SecurityException) {
            // Permission may have been changed between checking and posting.
            false
        }
    }

    fun repostLive(context: Context, request: JSONObject): Int {
        val alarms = request.optJSONArray("alarms") ?: return 0
        val labels = request.optJSONObject("labels") ?: JSONObject()
        val style = style(context, request, request.optBoolean("promote"))
        var sent = 0
        val now = System.currentTimeMillis()
        for (alarm in alarms.records()) {
            // The activity may have left its time window since Dart prepared it.
            if (
                alarm.optString("kind") != "live" ||
                    alarm.optLong("time") > now ||
                    alarm.optLong("end") <= now
            )
                continue
            if (!show(context, alarm, style = style, labels = labels)) return -1
            sent++
        }
        return sent
    }

    fun alarmKey(alarm: JSONObject): Int =
        ("${alarm.optString("kind")}:${alarm.optLong("time")}:${alarm.optString("identity",alarm.optString("title"))}")
            .hashCode()

    fun test(context: Context, labels: JSONObject): Boolean {
        val start = System.currentTimeMillis()
        return show(
            context,
            JSONObject()
                .put("room", "A101")
                .put("kind", "live")
                .put("title", labels.optString("title", "课程提醒测试"))
                .put("time", start)
                .put("criticalText", labels.optString("criticalText"))
                .put("end", start + 5 * 60 * 1000)
                .put("body", labels.optString("body", "课中提醒 5 分钟后自动结束")),
            demo = true,
            style = style(context, labels, labels.optBoolean("promote", true)),
            labels = labels,
        )
    }

    fun promotionAllowed(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 36 &&
            context.getSystemService(NotificationManager::class.java).canPostPromotedNotifications()
}
