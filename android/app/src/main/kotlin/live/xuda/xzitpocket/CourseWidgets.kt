package live.xuda.xzitpocket

import android.app.WallpaperColors
import android.app.WallpaperManager
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.os.BundleCompat
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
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
    private val names = listOf("schedule", "compact", "pair", "upcoming")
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
            for (id in manager.getAppWidgetIds(ComponentName(c, provider))) {
                active = true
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
                        render(c, snapshot, kind, size.width.toInt(), size.height.toInt(), id)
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
                manager.updateAppWidget(id, render(c, snapshot, kind, width, height, id))
            }
        }
        return active
    }

    private fun autoNight(c: Context, alpha: Int): Boolean {
        if (alpha < 128 && Build.VERSION.SDK_INT >= 31) {
            // System color hints only. No image read and no wallpaper permission.
            val palette = runCatching {
                c.getSystemService(WallpaperManager::class.java)
                    .getWallpaperColors(WallpaperManager.FLAG_SYSTEM)
            }
                .getOrNull()
            if (palette != null)
                return palette.colorHints and WallpaperColors.HINT_SUPPORTS_DARK_TEXT == 0
        }
        return c.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
            Configuration.UI_MODE_NIGHT_YES
    }

    internal fun render(
        c: Context,
        snapshot: WidgetSnapshot,
        kind: Int,
        width: Int,
        height: Int,
        id: Int,
    ): RemoteViews {
        val config = snapshot.config
        val style = config.optJSONObject("faces")?.optJSONObject(names[kind]) ?: config
        val photo = style.optString("image")
        val hideAtNight = photo.isNotEmpty() && style.optBoolean("hideDarkPhoto")
        val hidden = hideAtNight && autoNight(c, 255)
        // Android 12+ can reapply day/night values in the launcher without waking the app.
        val adaptive = hideAtNight && Build.VERSION.SDK_INT >= 31
        val background = if (hidden && !adaptive) null else snapshot.background(c, photo)
        val day = snapshot.day
        val alpha = (255 * style.optDouble("opacity", .95)).roundToInt().coerceIn(0, 255)
        val night =
            when (style.optInt("theme")) {
                1 -> false
                2 -> true
                else -> if (adaptive) false else autoNight(c, alpha)
            }
        val shadow = night && alpha < 128
        val headerLayout = if (shadow) R.layout.widget_heading_shadow else R.layout.widget_heading
        val rowLayout = if (shadow) R.layout.widget_lesson_shadow else R.layout.widget_lesson
        val layout =
            WidgetLayout(
                width,
                height,
                kind,
                style.optDouble("scale", 1.0).toFloat(),
                c.resources.configuration.fontScale,
                config.optInt("padding"),
            )
        val density = c.resources.displayMetrics.density
        val palette =
            if (config.optBoolean("monet") && android.os.Build.VERSION.SDK_INT >= 31)
                SystemPalette(c, night)
            else null
        val panel =
            palette?.colors?.get("background") ?: if (night) Color.rgb(28, 29, 32) else Color.WHITE
        val custom = style.optLong("ink").toInt().takeIf { it != 0 }
        val text =
            custom ?: palette?.colors?.get("onPrimaryContainer")
                ?: if (night) Color.WHITE else Color.rgb(29, 29, 33)
        val tint =
            if (custom != null || alpha < 128) text
            else
                palette?.colors?.get("onSurfaceVariant")
                    ?: if (night) Color.rgb(185, 185, 195) else Color.rgb(105, 109, 121)
        fun RemoteViews.setInk(view: Int, color: Int) {
            if (hideAtNight && Build.VERSION.SDK_INT >= 31)
                setColorInt(view, "setTextColor", color, Color.WHITE)
            else setTextColor(view, if (hidden) Color.WHITE else color)
        }
        val views = RemoteViews(c.packageName, R.layout.widget_schedule)
        views.setViewPadding(
            R.id.widget_root,
            0,
            (layout.top * density).roundToInt(),
            0,
            (layout.bottom * density).roundToInt(),
        )
        if (background != null) {
            views.setImageViewBitmap(R.id.widget_photo, background)
        }
        views.setViewVisibility(
            R.id.widget_photo,
            if (background == null) View.GONE else View.VISIBLE,
        )
        views.setInt(R.id.widget_photo, "setImageAlpha", alpha)
        if (hideAtNight && Build.VERSION.SDK_INT >= 31) {
            views.setColorInt(R.id.widget_photo, "setColorFilter", Color.TRANSPARENT, Color.BLACK)
            views.setColorInt(R.id.widget_backdrop, "setColorFilter", panel, Color.TRANSPARENT)
        } else {
            views.setInt(R.id.widget_backdrop, "setColorFilter", if (hidden) Color.BLACK else panel)
        }
        views.setInt(
            R.id.widget_backdrop,
            "setImageAlpha",
            if (background == null) alpha else (alpha * .40).roundToInt(),
        )
        val target = if (day.offset(kind, 0) == 1) "tomorrow" else "today"
        views.setOnClickPendingIntent(R.id.widget_root, CourseNotifications.open(c, target, id))
        val px = (layout.horizontal * density).roundToInt()
        val py = (layout.vertical * density).roundToInt()
        views.setViewPadding(R.id.widget_content, px, py, px, py)
        val mini = layout.mini
        views.setViewVisibility(R.id.widget_tomorrow, if (layout.pair) View.VISIBLE else View.GONE)
        val dateFormat = DateTimeFormatter.ofPattern("MM/dd")
        for (i in 0..(if (layout.pair) 1 else 0)) {
            val container = if (i == 0) R.id.widget_today else R.id.widget_tomorrow
            views.removeAllViews(container)
            val offset = day.offset(kind, i)
            val date = day.date.plusDays(offset.toLong())
            if (layout.pair) {
                views.setOnClickPendingIntent(
                    container,
                    CourseNotifications.open(c, if (offset == 0) "today" else "tomorrow", id),
                )
            }
            val list = snapshot.visible(date, upcoming = kind == 3)
            val maxRows = layout.rows
            val labels = snapshot.labels
            val label =
                if (offset == 0) labels.optString("today", "今日")
                else labels.optString("tomorrow", "明日")
            if (layout.hasHeader) {
                val heading = RemoteViews(c.packageName, headerLayout)
                val week = list.firstOrNull()?.optInt("week") ?: 0
                val suffix =
                    if (list.size > maxRows) " +${list.size-maxRows}"
                    else if (!mini && week > 0)
                        " " + labels.optString("week", "第%d周").replaceFirst("%d", week.toString())
                    else ""
                heading.setTextViewText(
                    R.id.widget_heading,
                    "$label ${date.format(dateFormat)}$suffix",
                )
                heading.setTextViewTextSize(
                    R.id.widget_heading,
                    TypedValue.COMPLEX_UNIT_DIP,
                    layout.heading,
                )
                heading.setInk(R.id.widget_heading, text)
                views.addView(container, heading)
            }
            if (list.isEmpty()) {
                val empty = RemoteViews(c.packageName, headerLayout)
                empty.setTextViewTextSize(
                    R.id.widget_heading,
                    TypedValue.COMPLEX_UNIT_DIP,
                    layout.heading,
                )
                empty.setInk(R.id.widget_heading, tint)
                empty.setTextViewText(
                    R.id.widget_heading,
                    if (snapshot.ready)
                        labels.optString(
                            if (offset == 0) "emptyToday" else "emptyTomorrow",
                            "${label}暂无安排",
                        )
                    else labels.optString("open", "点击打开课程表"),
                )
                views.addView(container, empty)
            }
            val lines = layout.lines(list.size)
            for (item in list.take(maxRows)) {
                val row = RemoteViews(c.packageName, rowLayout)
                val begin = item.optString("start")
                val end = item.optString("finish")
                val color =
                    if (item.has("courseTone") && palette != null)
                        palette.course(item.getInt("courseTone"))
                    else item.optLong("color", 0xff3482ff).toInt()
                val room = item.optString("compactRoom")
                row.setInt(R.id.widget_row_surface, "setImageAlpha", alpha)
                val short = lines == 0
                val range = if (layout.fullRange) "$begin–$end" else begin
                val teacher =
                    if (config.optBoolean("teacher", true)) item.optString("teacher") else ""
                val place = listOf(room, teacher).filter { it.isNotBlank() }.joinToString(" ")
                // The launcher runs a countdown itself. Without exact refreshes show
                // a fixed time, so a delayed update cannot count into negative time.
                val active = snapshot.inClass(item)
                val timer = active && snapshot.exact && layout.timerFits
                row.setViewVisibility(R.id.widget_timer, if (timer) View.VISIBLE else View.GONE)
                if (timer) {
                    row.setChronometerCountDown(R.id.widget_timer, true)
                    row.setChronometer(
                        R.id.widget_timer,
                        SystemClock.elapsedRealtime() + (item.optLong("end") - day.now),
                        null,
                        true,
                    )
                    row.setInk(R.id.widget_timer, text)
                    row.setTextViewTextSize(
                        R.id.widget_timer,
                        TypedValue.COMPLEX_UNIT_DIP,
                        layout.detail,
                    )
                }
                val status = if (active) labels.optString("inClass", "正在上课") else ""
                val subtitle =
                    listOf(status, if (mini) range else "", place)
                        .filter { it.isNotBlank() }
                        .joinToString(if (mini && lines > 1) "\n" else " ")
                row.setInt(R.id.widget_title, "setMaxLines", layout.titleLines(list.size))
                val title = item.optString("compactTitle")
                row.setViewVisibility(R.id.widget_times, if (mini) View.GONE else View.VISIBLE)
                row.setTextViewText(R.id.widget_times, if (short) begin else "$begin\n$end")
                row.setInk(R.id.widget_times, tint)
                row.setInt(R.id.widget_strip, "setBackgroundColor", color)
                row.setTextViewText(
                    R.id.widget_title,
                    if (short)
                        listOf(if (mini) begin else "", title, room)
                            .filter { it.isNotBlank() }
                            .joinToString(" ")
                    else title,
                )
                row.setTextViewText(R.id.widget_subtitle, subtitle)
                row.setInt(R.id.widget_subtitle, "setMaxLines", lines.coerceAtLeast(1))
                row.setTextViewTextSize(
                    R.id.widget_times,
                    TypedValue.COMPLEX_UNIT_DIP,
                    minOf(layout.detail, layout.title, 15f),
                )
                row.setViewVisibility(
                    R.id.widget_subtitle,
                    if (short || subtitle.isBlank()) View.GONE else View.VISIBLE,
                )
                row.setInk(R.id.widget_title, text)
                row.setInk(R.id.widget_subtitle, tint)
                row.setTextViewTextSize(
                    R.id.widget_title,
                    TypedValue.COMPLEX_UNIT_DIP,
                    layout.title,
                )
                row.setTextViewTextSize(
                    R.id.widget_subtitle,
                    TypedValue.COMPLEX_UNIT_DIP,
                    layout.detail,
                )
                views.addView(container, row)
            }
        }
        return views
    }
}
