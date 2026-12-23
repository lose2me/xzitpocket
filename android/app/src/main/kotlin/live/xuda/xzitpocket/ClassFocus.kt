package live.xuda.xzitpocket

import android.app.AutomaticZenRule
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.service.notification.Condition
import android.service.notification.ConditionProviderService

/** A rule owned by this app never toggles or resets the user's other DND modes. */
class ClassFocus : ConditionProviderService() {
    override fun onConnected() {
        Planner.request(this)
    }

    override fun onSubscribe(conditionId: Uri?) {
        if (conditionId == id(this)) {
            notifyCondition(condition(this, preferences(this).getBoolean("active", false)))
        }
    }

    override fun onUnsubscribe(conditionId: Uri?) = Unit

    companion object {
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

        fun apply(context: Context, enabled: Boolean, active: Boolean, mode: Int) {
            val service = context.getSystemService(NotificationManager::class.java)
            if (android.os.Build.VERSION.SDK_INT < 29 || !service.isNotificationPolicyAccessGranted)
                return
            val prefs = preferences(context)
            val existing = prefs.getString("rule", null)
            if (!enabled && existing == null) return
            try {
                if (!enabled) {
                    if (existing != null && service.getAutomaticZenRule(existing) != null) {
                        service.removeAutomaticZenRule(existing)
                    }
                    prefs.edit().clear().apply()
                    return
                }
                // If the user manually deleted the app rule, do not recreate it
                // until they opt in again.
                val filter =
                    when (mode) {
                        1 -> NotificationManager.INTERRUPTION_FILTER_ALARMS
                        2 -> NotificationManager.INTERRUPTION_FILTER_NONE
                        else -> NotificationManager.INTERRUPTION_FILTER_PRIORITY
                    }
                val rule =
                    if (existing == null) {
                        val owner = ComponentName(context, ClassFocus::class.java)
                        val next =
                            AutomaticZenRule(
                                context.getString(R.string.class_focus_rule),
                                owner,
                                id(context),
                                filter,
                                true,
                            )
                        service.addAutomaticZenRule(next).also {
                            prefs.edit().putString("rule", it).apply()
                        }
                    } else {
                        val current = service.getAutomaticZenRule(existing) ?: return
                        if (
                            prefs.getInt("mode", 0) != mode && current.interruptionFilter != filter
                        ) {
                            current.interruptionFilter = filter
                            if (!service.updateAutomaticZenRule(existing, current)) return
                        }
                        existing
                    }
                prefs.edit().putBoolean("active", active).putInt("mode", mode).apply()
                service.setAutomaticZenRuleState(rule, condition(context, active))
            } catch (_: SecurityException) {
                // Policy access was revoked.
            }
        }
    }
}
