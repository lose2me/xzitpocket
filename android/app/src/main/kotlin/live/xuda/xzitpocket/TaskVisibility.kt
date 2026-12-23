package live.xuda.xzitpocket

import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.content.Intent

/** The preference is scoped to this device and the app's own launcher tasks. */
internal class TaskVisibility(private val host: Activity) {
    private val prefs = host.getSharedPreferences("task", Context.MODE_PRIVATE)
    private val hidden
        get() = prefs.getBoolean("hidden", false)

    fun restore() {
        if (prefs.contains("hidden")) runCatching { apply(hidden) }
    }

    fun access(update: Boolean?): Boolean {
        if (update != null) {
            apply(update)
            prefs.edit().putBoolean("hidden", update).apply()
        }
        return hidden
    }

    private fun apply(exclude: Boolean) {
        val manager = host.getSystemService(ActivityManager::class.java)
        // Older installs can retain a separate card launched by a widget.
        // Never change an external task that merely opened this activity.
        val own =
            manager.appTasks.mapNotNull { task ->
                val root = task.taskInfo?.baseIntent ?: return@mapNotNull null
                if (root.component != host.componentName) return@mapNotNull null
                val old = root.flags and Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS != 0
                task to old
            }
        check(own.isNotEmpty())
        val changed = mutableListOf<ActivityManager.AppTask>()
        try {
            for ((task, old) in own) {
                if (old == exclude) continue
                task.setExcludeFromRecents(exclude)
                changed.add(task)
            }
        } catch (e: RuntimeException) {
            for (task in changed) runCatching { task.setExcludeFromRecents(!exclude) }
            throw e
        }
    }
}
