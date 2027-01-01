package live.xuda.xzitpocket

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews
import androidx.core.os.BundleCompat
import org.json.JSONObject

open class ScheduleWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val result = goAsync()
        Planner.request(context) { result.finish() }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        val result = goAsync()
        Planner.request(context) { result.finish() }
    }

    override fun onDisabled(context: Context) {
        val result = goAsync()
        Planner.request(context) { result.finish() }
    }
}

class DayWidget : ScheduleWidget()

class CompactWidget : ScheduleWidget()

class TwoDayWidget : ScheduleWidget()

class NextWidget : ScheduleWidget()

internal object CourseWidgets {
    private val types =
        listOf(
            DayWidget::class.java,
            CompactWidget::class.java,
            TwoDayWidget::class.java,
            NextWidget::class.java,
        )

    fun pin(c: Context, index: Int): Boolean {
        val manager = AppWidgetManager.getInstance(c)
        return manager.isRequestPinAppWidgetSupported &&
            index in types.indices &&
            manager.requestPinAppWidget(ComponentName(c, types[index]), null, null)
    }

    fun update(c: Context, root: JSONObject): Boolean {
        val manager = AppWidgetManager.getInstance(c)
        val snapshot by
            lazy(LazyThreadSafetyMode.NONE) {
                WidgetSnapshot(root, System.currentTimeMillis(), Planner.exact(c))
            }
        var active = false
        for ((kind, provider) in types.withIndex()) {
            val ids = manager.getAppWidgetIds(ComponentName(c, provider))
            if (ids.isEmpty()) continue
            active = true
            val renderer = WidgetRenderer(c, snapshot, kind)
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                // Android 12+ launchers may provide distinct exact sizes for rotation,
                // fold states and other surfaces. Do not infer those from orientation.
                val sizes =
                    if (Build.VERSION.SDK_INT >= 31) {
                        BundleCompat.getParcelableArrayList(
                                options,
                                AppWidgetManager.OPTION_APPWIDGET_SIZES,
                                SizeF::class.java,
                            )
                            .orEmpty()
                            .filter { it.width > 0 && it.height > 0 }
                            .distinct()
                            .take(16)
                    } else emptyList()
                if (Build.VERSION.SDK_INT >= 31 && sizes.isNotEmpty()) {
                    val layouts = sizes.associateWith { size ->
                        renderer.render(size.width.toInt(), size.height.toInt(), id)
                    }
                    manager.updateAppWidget(id, RemoteViews(layouts))
                    continue
                }
                val portrait =
                    c.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
                val width =
                    options.getInt(
                        if (portrait) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH
                        else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,
                        260,
                    )
                val height =
                    options.getInt(
                        if (portrait) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT
                        else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,
                        120,
                    )
                manager.updateAppWidget(id, renderer.render(width, height, id))
            }
        }
        return active
    }
}
