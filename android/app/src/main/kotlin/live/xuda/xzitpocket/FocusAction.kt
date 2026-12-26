package live.xuda.xzitpocket

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import org.json.JSONObject

/** A manual choice expires with this class. It never changes the automatic setting. */
internal data class FocusOverride(val until: Long = 0, val mute: Boolean = false) {
    fun effectiveEnd(scheduled: Long, now: Long): Long =
        when {
            now >= until -> scheduled
            mute -> maxOf(scheduled, until)
            else -> 0L
        }

    fun toggle(scheduled: Long, end: Long, now: Long): FocusOverride =
        FocusOverride(end, effectiveEnd(scheduled, now) <= now)
}

internal object FocusAction {
    const val TOGGLE = "live.xuda.xzitpocket.TOGGLE_FOCUS"

    fun intent(context: Context, key: Int, until: Long): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            key,
            Intent(context, ScheduleReceiver::class.java)
                .setAction(TOGGLE)
                .putExtra("id", key)
                .putExtra("until", until),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    fun update(
        context: Context,
        prefs: SharedPreferences,
        settings: JSONObject,
        labels: JSONObject,
        scheduled: Long,
        now: Long,
        action: Intent?,
    ): Long {
        val enabled = settings.optBoolean("enabled")
        val automatic = enabled && settings.optBoolean("dnd")
        val saved = prefs.getLong("overrideUntil", 0L)
        if (!automatic && saved == 0L && action == null) {
            ClassFocus.apply(context, false, 0L, 0)
            return Long.MAX_VALUE
        }
        var choice =
            if (enabled && saved > now) FocusOverride(saved, prefs.getBoolean("mute", false))
            else FocusOverride()
        val selectedEnd = action?.getLongExtra("until", 0L) ?: 0L
        var toggled = false
        if (action != null && selectedEnd > now) {
            val manager = context.getSystemService(NotificationManager::class.java)
            val id = action.getIntExtra("id", 0)
            when {
                !enabled -> toast(context, labels.optString("focusReminder", "请先开启课程提醒"))
                !manager.isNotificationPolicyAccessGranted ->
                    toast(context, labels.optString("focusPermission", "请先授予勿扰权限"))
                manager.activeNotifications.any { it.id == id } -> {
                    choice = choice.toggle(scheduled, selectedEnd, now)
                    toggled = true
                }
            }
        }
        val until = choice.effectiveEnd(scheduled, now)
        val applied =
            ClassFocus.apply(context, automatic || until > now, until, settings.optInt("focusMode"))
        if (toggled) {
            val text =
                when {
                    !applied -> labels.optString("focusFailure", "请检查勿扰权限")
                    choice.mute -> labels.optString("focusEnabled", "已开启上课勿扰，下课后恢复")
                    else -> labels.optString("focusDisabled", "已关闭上课勿扰")
                }
            toast(context, text)
        }
        if (!applied) choice = FocusOverride()
        if (saved != choice.until || toggled) {
            prefs.edit().putLong("overrideUntil", choice.until).putBoolean("mute", choice.mute).apply()
        }
        return if (choice.until > now) choice.until else Long.MAX_VALUE
    }

    private fun toast(context: Context, text: String) {
        Handler(Looper.getMainLooper()).post { Toast.makeText(context, text, Toast.LENGTH_SHORT).show() }
    }
}
