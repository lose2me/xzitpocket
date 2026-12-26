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
        window: NoticeWindow? = null,
        labels: JSONObject = JSONObject(),
    ): Boolean {
        val manager = manager(context, labels)
        if (!manager.areNotificationsEnabled()) return false
        val phase = window?.phase
        val begins = alarm.optLong("begins")
        val key = key(alarm, phase, demo)
        val now = System.currentTimeMillis()
        val ongoing = window != null && style.ongoing
        if (window != null && window.until <= now) return false
        val title =
            when (phase) {
                NoticePhase.UPCOMING, NoticePhase.STARTED ->
                    alarm.optString("courseTitle", alarm.optString("title"))
                NoticePhase.IN_CLASS -> alarm.optString("title")
                null -> leadTimeTitle(
                    begins,
                    now,
                    alarm.optString("leadTitle"),
                    alarm.optString("startsTitle"),
                    alarm.optString("title"),
                ) ?: return false
            }
        val body = alarm.optString("body")
        val channel = if (window != null) LIVE else ALERT
        if (
            manager.getNotificationChannel(channel)?.importance ==
                NotificationManager.IMPORTANCE_NONE
        )
            return false
        val tap = open(context, alarm.optString("target", "today"), key)
        val builder =
            NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_schedule)
                .setColor(alarm.optLong("color", 0xff3482ff).toInt())
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setContentTitle(title)
                .setContentText(body)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setContentIntent(tap)
                .setOnlyAlertOnce(true)
                .setAutoCancel(!ongoing)
        if (window != null) {
            val before = phase == NoticePhase.UPCOMING
            val end = window.until
            val start = alarm.optLong("phaseStart", alarm.optLong("time"))
            if (phase != NoticePhase.IN_CLASS) {
                builder.addAction(R.drawable.ic_schedule, labels.optString("view", "查看课表"), tap)
                if (Build.VERSION.SDK_INT >= 29) {
                    val toggle = FocusAction.intent(context, key, alarm.optLong("end"))
                    builder.addAction(R.drawable.ic_schedule, labels.optString("focus", "上课勿扰"), toggle)
                }
            }
            builder.setTimeoutAfter(end - now).setShowWhen(false)
            if (ongoing) {
                builder.setOngoing(true).setRequestPromotedOngoing(style.promote)
                if (phase != NoticePhase.STARTED) {
                    style.island?.let {
                        builder.addExtras(SuperIsland.extras(context, it, alarm, before, now, end))
                    }
                }
            }
            if (phase == NoticePhase.STARTED) {
                val text = "${LiveClock.clock(begins)} ${labels.optString("now", "现在上课")}"
                builder.setContentText(text).setStyle(NotificationCompat.BigTextStyle().bigText(text))
                if (style.promote) builder.setShortCriticalText(title)
            } else if (before || ongoing) {
                LiveClock.format(
                    builder, alarm, labels, before, start, end, now,
                    promoted = style.promote,
                )
            } else {
                builder.setStyle(NotificationCompat.BigTextStyle().bigText(body))
            }
        } else {
            builder.setStyle(NotificationCompat.BigTextStyle().bigText(body))
            if (begins > now) builder.setTimeoutAfter(begins - now)
        }
        return try {
            val notice = builder.build()
            manager.notify(key, notice)
            LiveClock.schedule(context, notice, key, now)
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
            val window = NoticeWindow(NoticePhase.IN_CLASS, alarm.getLong("end"))
            if (!show(context, alarm, style = style, window = window, labels = labels)) return -1
            sent++
        }
        return sent
    }

    fun key(alarm: JSONObject, phase: NoticePhase?, demo: Boolean = false): Int {
        if (demo) return DEMO + (phase?.ordinal ?: 0)
        val kind = if (phase == NoticePhase.STARTED) "started" else alarm.optString("kind")
        val id = alarm.optString("identity", alarm.optString("title"))
        return "$kind:${alarm.optLong("time")}:$id".hashCode()
    }

    fun promotionAllowed(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 36 &&
            context.getSystemService(NotificationManager::class.java).canPostPromotedNotifications()
}
