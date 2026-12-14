package live.xuda.xzitpocket.widget

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.text.format.DateUtils
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import live.xuda.xzitpocket.MainActivity
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.UUID

private fun reminderHistory(context: Context) =
    context.getSharedPreferences("course_reminder_history", Context.MODE_PRIVATE)

// Alarm slots and widget IDs change when the schedule is sorted or refreshed.
// Keep an occurrence stable across those changes without storing student IDs.
private fun reminderKey(studentId: String, start: Long, title: String): String =
    UUID.nameUUIDFromBytes("$studentId|$start|${title.trim()}".toByteArray()).toString()

internal object CourseReminderScheduler {
    private const val TAG = "CourseReminderScheduler"
    private const val REQUEST_BASE = 51000
    private const val REQUEST_COUNT = 100

    @Synchronized
    internal fun refreshNow(context: Context) {
        // A clock/date change can move the eight-day snapshot window. Refresh
        // the derived snapshot before calculating alarm trigger times.
        WidgetDataSynchronizer.refreshSnapshotIfNeeded(context)
        WorkManagerHelper.reconcilePeriodicWork(context)
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return
        cancelAlarms(context, alarmManager)

        val prefs = context.getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE,
        )
        val remindersEnabled = prefs.getBoolean("flutter.course_reminder_enabled", false)
        val minutes = (prefs.all["flutter.course_reminder_minutes"] as? Number)
            ?.toInt()
            ?.coerceIn(1, 60)
            ?: 15
        val snapshot = WidgetPrefsRepository.readSnapshot(context)
        val exactAlarmsAllowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarmManager.canScheduleExactAlarms()
        Log.i(
            TAG,
            "refresh enabled=$remindersEnabled minutes=$minutes " +
                "snapshotHasSchedule=${snapshot.hasSchedule} courses=${snapshot.courses.size} " +
                "exactAllowed=$exactAlarmsAllowed",
        )
        if (!remindersEnabled) return

        val now = System.currentTimeMillis()
        val studentId = prefs.getString("flutter.student_id", null).orEmpty()
        val history = reminderHistory(context)
        val posted = history.all
        val expired = posted.filterValues { it is Long && it < now - DateUtils.DAY_IN_MILLIS }
        if (expired.isNotEmpty()) {
            val editor = history.edit()
            expired.keys.forEach { editor.remove(it) }
            editor.apply()
        }
        val scheduled = mutableSetOf<String>()
        val dateFormat = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US)
        var slot = 0
        var invalidTimes = 0
        var elapsedCourses = 0
        snapshot.courses
            .asSequence()
            .sortedWith(compareBy({ it.date }, { it.startTime }, { it.title }))
            .forEach { course ->
                if (slot >= REQUEST_COUNT) return@forEach
                val start = runCatching {
                    dateFormat.parse("${course.date} ${course.startTime}")?.time
                }.getOrNull()
                if (start == null) {
                    invalidTimes++
                    return@forEach
                }
                if (start <= now) {
                    elapsedCourses++
                    return@forEach
                }
                val key = reminderKey(studentId, start, course.title)
                if (key in posted || !scheduled.add(key)) return@forEach
                // A first reminder is still useful when enabled inside the lead window.
                val triggerAt = maxOf(start - minutes * DateUtils.MINUTE_IN_MILLIS, now + 1_000L)
                val requestCode = REQUEST_BASE + slot++
                val intent = Intent(context, CourseReminderReceiver::class.java).apply {
                    action = ACTION_REMINDER
                    putExtra(EXTRA_COURSE_ID, key)
                    putExtra(EXTRA_START, start)
                    putExtra(EXTRA_TITLE, course.title)
                    putExtra(EXTRA_PLACE, course.place)
                }
                val pendingIntent = PendingIntent.getBroadcast(
                    context,
                    requestCode,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                if (exactAlarmsAllowed) {
                    alarmManager.setExactAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP,
                        triggerAt,
                        pendingIntent,
                    )
                } else {
                    // Android 12+ may deny exact alarms. Keep reminders useful
                    // with an inexact idle-safe alarm instead of dropping them.
                    alarmManager.setAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP,
                        triggerAt,
                        pendingIntent,
                    )
                }
            }
        Log.i(
            TAG,
            "scheduled=$slot invalidTimes=$invalidTimes alreadyStarted=$elapsedCourses",
        )
    }

    private fun cancelAlarms(context: Context, alarmManager: AlarmManager) {
        repeat(REQUEST_COUNT) { index ->
            val requestCode = REQUEST_BASE + index
            val intent = Intent(context, CourseReminderReceiver::class.java).apply {
                action = ACTION_REMINDER
            }
            PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )?.let {
                alarmManager.cancel(it)
                it.cancel()
            }
        }
    }
}

internal const val ACTION_REMINDER = "live.xuda.xzitpocket.action.COURSE_REMINDER"
internal const val EXTRA_REQUEST_CODE = "request_code"
internal const val EXTRA_COURSE_ID = "course_id"
internal const val EXTRA_TITLE = "course_title"
internal const val EXTRA_PLACE = "course_place"
private const val EXTRA_START = "course_start"
private const val CHANNEL_ID = "course_reminders"
private const val REMINDER_RECEIVER_TAG = "CourseReminderReceiver"

internal class CourseReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val notificationManager =
            context.getSystemService(NotificationManager::class.java) ?: return
        Log.i(
            REMINDER_RECEIVER_TAG,
            "received action=${intent?.action} hasCourseId=${intent?.hasExtra(EXTRA_COURSE_ID)}",
        )
        if (intent?.action == ACTION_DISMISS) {
            notificationManager.cancel(intent.getIntExtra(EXTRA_REQUEST_CODE, 0))
            return
        }
        if (intent?.action != ACTION_REMINDER) return
        val key = intent.getStringExtra(EXTRA_COURSE_ID) ?: return
        val start = intent.getLongExtra(EXTRA_START, 0L)
        val history = reminderHistory(context)
        // A previously queued alarm can arrive after another copy was posted.
        if (start <= System.currentTimeMillis() || history.contains(key)) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            Log.w(REMINDER_RECEIVER_TAG, "skip: POST_NOTIFICATIONS is denied")
            return
        }

        val channel = NotificationChannel(
            CHANNEL_ID,
            "课程提醒",
            NotificationManager.IMPORTANCE_HIGH,
        )
        notificationManager.createNotificationChannel(channel)
        if (!notificationManager.areNotificationsEnabled() ||
            notificationManager.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE
        ) return

        val prefs = context.getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE,
        )
        // An alarm can race with the settings write/cancel operation. Recheck
        // the switch at delivery time so disabling reminders is authoritative.
        if (!prefs.getBoolean("flutter.course_reminder_enabled", false)) {
            Log.i(REMINDER_RECEIVER_TAG, "skip: course reminders are disabled")
            return
        }
        val compatibility = prefs.getBoolean(
            "flutter.wearable_notification_compatibility",
            false,
        )
        val courseTitle = intent.getStringExtra(EXTRA_TITLE).orEmpty()
        val studentId = prefs.getString("flutter.student_id", null).orEmpty()
        if (key != reminderKey(studentId, start, courseTitle)) return
        // A reschedule can reuse an alarm slot while its notification is still visible.
        val requestCode = key.hashCode()
        val title = courseTitle.ifBlank { "即将上课" }
        val place = intent.getStringExtra(EXTRA_PLACE).orEmpty()
        val dismissIntent = PendingIntent.getBroadcast(
            context,
            requestCode,
            Intent(context, CourseReminderReceiver::class.java).apply {
                action = ACTION_DISMISS
                putExtra(EXTRA_REQUEST_CODE, requestCode)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(if (place.isBlank()) "课程即将开始" else place)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setOnlyAlertOnce(true)
            .setShowWhen(true)
            .setOngoing(!compatibility)
            .setAutoCancel(compatibility)
            .setRequestPromotedOngoing(!compatibility)
            .setShortCriticalText(title)
            .addAction(0, "关闭", dismissIntent)
            .setContentIntent(
                PendingIntent.getActivity(
                    context,
                    requestCode,
                    Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        notificationManager.notify(requestCode, builder.build())
        // Record delivery, not just the close action: swipes, auto-cancel and
        // wearable dismissals must not cause a second alert on the next sync.
        history.edit().putLong(key, start).apply()
        Log.i(
            REMINDER_RECEIVER_TAG,
            "posted id=$requestCode channelImportance=${notificationManager.getNotificationChannel(CHANNEL_ID)?.importance} " +
                "interruptionFilter=${notificationManager.currentInterruptionFilter}",
        )
    }

    companion object {
        private const val ACTION_DISMISS =
            "live.xuda.xzitpocket.action.DISMISS_COURSE_REMINDER"
    }
}
