package live.xuda.xzitpocket

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper

/** One OS alarm per boundary. A running process can keep time even when Android
 * batches inexact alarms. Local callbacks never wake or hold the device. */
internal object ReminderTimers {
    private val handler = Handler(Looper.getMainLooper())
    private val pending = mutableMapOf<PendingIntent, Runnable>()

    @Synchronized
    fun schedule(context: Context, intent: Intent, key: Int, at: Long, wake: Boolean) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val alarm =
            PendingIntent.getBroadcast(
                context,
                key,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        pending.remove(alarm)?.let(handler::removeCallbacks)
        if (at == Long.MAX_VALUE) {
            manager.cancel(alarm)
            return
        }
        if (Planner.exact(context)) {
            try {
                if (wake) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
                else manager.setExact(AlarmManager.RTC, at, alarm)
                return
            } catch (_: SecurityException) {
                // Access changed after canScheduleExactAlarms().
            }
        }
        if (wake) manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        else manager.set(AlarmManager.RTC, at, alarm)
        val callback =
            object : Runnable {
                override fun run() {
                    synchronized(this@ReminderTimers) {
                        if (!pending.remove(alarm, this)) return
                    }
                    Planner.request(context, intent)
                }
            }
        pending[alarm] = callback
        handler.postDelayed(callback, (at - System.currentTimeMillis()).coerceAtLeast(0L))
    }
}
