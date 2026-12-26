package live.xuda.xzitpocket

import android.app.AutomaticZenRule
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Build
import android.service.notification.Condition
import android.service.notification.ConditionProviderService
import android.service.notification.ZenPolicy

// Don't override a manual dismissal when an overlapping class extends the deadline.
internal fun focusTransition(previous: Long, until: Long, now: Long): Boolean =
    if (until > now) previous <= now else previous != 0L

/** A rule owned by this app never toggles or resets the user's other DND modes. */
class ClassFocus : ConditionProviderService() {
    override fun onConnected() {
        Planner.request(this)
    }

    override fun onSubscribe(conditionId: Uri?) {
        if (conditionId == id(this)) {
            val until = preferences(this).getLong("until", 0L)
            notifyCondition(condition(this, until > System.currentTimeMillis()))
        }
    }

    override fun onUnsubscribe(conditionId: Uri?) = Unit

    companion object {
        private const val SILENT = 3

        private fun preferences(context: Context) =
            context.getSharedPreferences("focus", Context.MODE_PRIVATE)

        private fun id(context: Context) = Uri.parse("condition://${context.packageName}/course")

        private fun condition(context: Context, active: Boolean) =
            Condition(
                id(context),
                context.getString(R.string.class_focus),
                "",
                "",
                0,
                if (active) Condition.STATE_TRUE else Condition.STATE_FALSE,
                Condition.FLAG_RELEVANT_NOW,
            )

        // A private Zen rule keeps alarms and media audible while muting calls,
        // vibration and notification sounds. Never write the global ringer mode.
        private fun silentPolicy(): ZenPolicy =
            ZenPolicy.Builder()
                .disallowAllSounds()
                .allowAlarms(true)
                .allowMedia(true)
                .showAllVisualEffects()
                .apply {
                    if (Build.VERSION.SDK_INT >= 35) allowPriorityChannels(false)
                }
                .build()

        fun apply(context: Context, enabled: Boolean, until: Long, mode: Int) {
            if (Build.VERSION.SDK_INT < 29) return
            val prefs = preferences(context)
            val existing = prefs.getString("rule", null)
            if (!enabled && existing == null) return
            val service = context.getSystemService(NotificationManager::class.java)
            if (!service.isNotificationPolicyAccessGranted) {
                if (prefs.contains("until")) prefs.edit().remove("until").apply()
                return
            }
            try {
                if (!enabled) {
                    if (existing != null) service.removeAutomaticZenRule(existing)
                    prefs.edit().clear().apply()
                    return
                }
                val now = System.currentTimeMillis()
                val previous = prefs.getLong("until", -1L)
                val lastMode = prefs.getInt("mode", 0)
                if (existing != null && mode == lastMode && !focusTransition(previous, until, now)) {
                    if (previous != until) prefs.edit().putLong("until", until).apply()
                    return
                }

                val current = existing?.let(service::getAutomaticZenRule)
                // Regranting access may need a fresh rule. Respect a manual deletion.
                if (existing != null && current == null && previous >= 0L) return
                val filter =
                    when (mode) {
                        1 -> NotificationManager.INTERRUPTION_FILTER_ALARMS
                        2 -> NotificationManager.INTERRUPTION_FILTER_NONE
                        else -> NotificationManager.INTERRUPTION_FILTER_PRIORITY
                    }

                // Android merges policy updates. A null policy won't restore the
                // system's priority contacts after leaving our custom silent mode.
                val reset = lastMode == SILENT && mode != SILENT
                val rule =
                    if (current == null || reset) {
                        val next =
                            AutomaticZenRule(
                                context.getString(R.string.class_focus_rule),
                                ComponentName(context, ClassFocus::class.java),
                                null,
                                id(context),
                                if (mode == SILENT) silentPolicy() else null,
                                filter,
                                current?.isEnabled ?: true,
                            )
                        if (current != null && !service.removeAutomaticZenRule(existing)) return
                        service.addAutomaticZenRule(next)
                    } else {
                        if (lastMode != mode) {
                            current.interruptionFilter = filter
                            if (mode == SILENT) current.zenPolicy = silentPolicy()
                            if (!service.updateAutomaticZenRule(existing, current)) return
                        }
                        existing
                    }
                service.setAutomaticZenRuleState(rule, condition(context, until > now))
                prefs.edit().putString("rule", rule).putLong("until", until).putInt("mode", mode).apply()
            } catch (_: SecurityException) {
                // Policy access was revoked.
                prefs.edit().remove("until").apply()
            }
        }
    }
}
