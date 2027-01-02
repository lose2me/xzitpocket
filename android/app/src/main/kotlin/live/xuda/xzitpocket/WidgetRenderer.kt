package live.xuda.xzitpocket

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate
import kotlin.math.roundToInt
import org.json.JSONObject

/** Bind a projected day to the responsive layout selected by the launcher. */
internal class WidgetRenderer(
    private val c: Context,
    private val snapshot: WidgetSnapshot,
    private val kind: Int,
) {
    private val labels = snapshot.labels
    private val config = snapshot.config
    private val day = snapshot.day
    private val theme = WidgetTheme(c, snapshot, kind)
    private val emptyLayout = if (theme.shadow) R.layout.widget_heading_shadow else R.layout.widget_heading
    private val rowLayout = if (theme.shadow) R.layout.widget_lesson_shadow else R.layout.widget_lesson
    private val density = c.resources.displayMetrics.density

    private fun px(dp: Int) = (dp * density).roundToInt()

    private fun RemoteViews.show(id: Int, visible: Boolean) =
        setViewVisibility(id, if (visible) View.VISIBLE else View.GONE)

    fun render(width: Int, height: Int, id: Int): RemoteViews {
        val layout =
            WidgetLayout(
                width,
                height,
                kind,
                theme.scale,
                c.resources.configuration.fontScale,
                config.optInt("padding"),
            )
        val views = RemoteViews(c.packageName, R.layout.widget_schedule)
        views.setViewPadding(
            R.id.widget_root,
            0,
            px(layout.top),
            0,
            px(layout.bottom),
        )
        theme.backdrop(views, width, height - layout.top - layout.bottom)
        val target = if (day.offset(kind, 0) == 1) "tomorrow" else "today"
        views.setOnClickPendingIntent(R.id.widget_root, CourseNotifications.open(c, target, id))
        views.setViewPadding(
            R.id.widget_content, px(layout.horizontal), px(layout.vertical),
            px(layout.horizontal), px(layout.bottomInset),
        )
        views.show(R.id.widget_tomorrow, layout.pair)
        for (column in 0..(if (layout.pair) 1 else 0)) {
            val container = if (column == 0) R.id.widget_today else R.id.widget_tomorrow
            views.removeAllViews(container)
            val offset = day.offset(kind, column)
            val date = day.date.plusDays(offset.toLong())
            if (layout.pair) {
                views.setOnClickPendingIntent(
                    container,
                    CourseNotifications.open(c, if (offset == 0) "today" else "tomorrow", id),
                )
            }
            val items = snapshot.visible(date, upcoming = kind == 3)
            if (layout.hasHeader) views.addView(container, header(date, layout))
            when {
                items.isEmpty() -> {
                    val empty = RemoteViews(c.packageName, emptyLayout)
                    empty.label(R.id.widget_heading, snapshot.emptyMessage(date), layout.heading, theme.emptyColor)
                    views.addView(container, empty)
                }
                layout.overview -> views.addView(container, overview(items, layout))
                else -> for (item in items.take(layout.rows)) {
                    views.addView(container, lesson(item, layout, items.size))
                }
            }
        }
        return views
    }

    private fun RemoteViews.label(id: Int, value: String, size: Float, ink: Int) {
        setTextViewText(id, value)
        setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, size)
        theme.ink(this, id, ink)
    }

    private fun header(date: LocalDate, layout: WidgetLayout): RemoteViews {
        val weekday = config.optJSONArray("weekdays")?.optString(date.dayOfWeek.value - 1).orEmpty()
        val week = config.optJSONObject("weekTitles")?.optString(date.toString()).orEmpty()
        val prefix = when {
            date == day.date -> labels.optString("today", "今日")
            kind == 0 -> labels.optString("tomorrowTitle", "明日课程")
            else -> labels.optString("nextDay", "明天")
        }
        val title = when {
            weekday.isEmpty() -> prefix
            kind == 1 -> weekday
            kind == 3 -> if (date == day.date) weekday else prefix
            else -> "$prefix / $weekday"
        }
        val res = if (theme.shadow) R.layout.widget_date_shadow else R.layout.widget_date
        return RemoteViews(c.packageName, res).apply {
            setViewPadding(R.id.widget_date, px(4), 0, px(4), px(layout.headerGap))
            label(R.id.widget_heading, title, layout.heading, theme.heading)
            label(R.id.widget_week, if (layout.pair) "" else week, layout.heading, theme.heading)
        }
    }

    private fun lesson(item: JSONObject, layout: WidgetLayout, count: Int): RemoteViews {
        val mini = layout.mini
        val lines = layout.lines(count)
        val stacked = mini && lines > 1
        val begin = item.optString("start")
        val end = item.optString("finish")
        val range = if (layout.fullRange(stacked)) "$begin-$end" else begin
        val title = item.optString("compactTitle")
        val room = item.optString("compactRoom")
        val info = buildList {
            if (!mini) add(item.optString("section"))
            add(room)
            if (config.optBoolean("teacher", true)) add(item.optString("teacher"))
        }.filter { it.isNotBlank() }.joinToString("｜")
        val subtitle = if (mini && !stacked) "$range $info".trimEnd() else info
        val active = snapshot.inClass(item)
        val compact = lines == 0
        val name = if (compact) listOf(if (mini) begin else "", title, room)
            .filter { it.isNotBlank() }.joinToString(" ") else title

        return RemoteViews(c.packageName, rowLayout).apply {
            setViewPadding(R.id.widget_row, 0, px(layout.spacing - 3), 0, px(3))
            setViewPadding(R.id.widget_row_content, px(if (mini) 8 else 12), 0, px(12), 0)
            theme.surface(this, active, mini)
            val inset = px(if (compact) 4 else 10)
            setViewPadding(R.id.widget_strip, 0, inset, 0, inset)
            setInt(R.id.widget_strip, "setColorFilter", theme.color(item))

            show(R.id.widget_range, !mini)
            if (!mini) {
                label(R.id.widget_times, begin, layout.detail, theme.startColor)
                show(R.id.widget_finish, !compact)
                if (!compact) label(R.id.widget_finish, end, layout.detail, theme.tint)
            }
            setInt(R.id.widget_title, "setMaxLines", layout.titleLines(count))
            label(R.id.widget_title, name, layout.title, theme.text)
            show(R.id.widget_stacked_time, stacked)
            if (stacked) label(R.id.widget_stacked_time, range, layout.stackedTimeSize, theme.startColor)
            show(R.id.widget_subtitle, !compact && subtitle.isNotEmpty())
            if (!compact && subtitle.isNotEmpty()) {
                setInt(R.id.widget_subtitle, "setMaxLines", if (stacked) lines - 1 else lines)
                label(R.id.widget_subtitle, subtitle, layout.detail, theme.tint)
            }
            setTimer(item, layout)
            val showEnd = active && layout.timerFits && !snapshot.exact
            show(R.id.widget_status, showEnd)
            if (showEnd) {
                val status = end + " " + labels.optString("ends", "下课")
                label(R.id.widget_status, status, layout.heading, theme.accent)
            }
            if (active) {
                val state = labels.optString("inClass", "正在上课")
                setContentDescription(R.id.widget_title, "$title $state")
            }
        }
    }

    private fun overview(items: List<JSONObject>, layout: WidgetLayout): RemoteViews {
        val item = items.first()
        val active = snapshot.inClass(item)
        val time = item.optString("start") + "-" + item.optString("finish")
        val room = item.optString("compactRoom")
        val more = if (items.size == 1) labels.optString("noMore", "没有其他课程")
            else labels.optString("more", "还有%d节课").replace("%d", (items.size - 1).toString())
        val res = if (theme.shadow) R.layout.widget_overview_shadow else R.layout.widget_overview
        return RemoteViews(c.packageName, res).apply {
            val gap = layout.overviewGap * density
            setViewPadding(R.id.widget_name_line, 0, 0, 0, (10 * gap).roundToInt())
            setViewPadding(R.id.widget_room_line, 0, (4 * gap).roundToInt(), 0, 0)
            setViewPadding(R.id.widget_footer, 0, (18 * gap).roundToInt(), 0, 0)
            label(R.id.widget_title, item.optString("compactTitle"), layout.overviewTitle, theme.text)
            label(R.id.widget_times, time, layout.overviewDetail, theme.tint)
            label(R.id.widget_subtitle, room, layout.overviewDetail, theme.tint)
            show(R.id.widget_room_line, room.isNotEmpty())
            val status = if (active) labels.optString("inClass", "正在上课") + " " else ""
            setContentDescription(R.id.widget_times, status + time)
            setTimer(item, layout)
            show(R.id.widget_footer, layout.summary)
            if (!layout.summary) return@apply
            label(R.id.widget_remaining, more, layout.detail, theme.tint)
            val indicators = dots(items, if (active) 1 else 0, layout.scale)
            setImageViewBitmap(R.id.widget_dots, indicators)
            show(R.id.widget_dots, indicators != null)
        }
    }

    // Keep all eight indicators in a single small image in the launcher process.
    private fun dots(items: List<JSONObject>, start: Int, scale: Float): Bitmap? {
        val count = minOf(8, items.size - start)
        if (count == 0) return null
        val size = (7 * density * scale).roundToInt()
        val step = size + (4 * density * scale).roundToInt()
        val bitmap = Bitmap.createBitmap(size + step * (count - 1), size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val radius = size / 2f
        repeat(count) { i ->
            paint.color = theme.color(items[start + i])
            canvas.drawCircle(radius + step * i, radius, radius, paint)
        }
        return bitmap
    }

    // A launcher countdown needs a reliable refresh at the end of class.
    private fun RemoteViews.setTimer(item: JSONObject, layout: WidgetLayout) {
        val timer = snapshot.inClass(item) && snapshot.exact && layout.timerFits
        show(R.id.widget_timer, timer)
        if (timer) {
            setChronometerCountDown(R.id.widget_timer, true)
            setChronometer(
                R.id.widget_timer,
                SystemClock.elapsedRealtime() + (item.optLong("end") - day.now),
                null,
                true,
            )
            theme.ink(this, R.id.widget_timer, theme.accent)
            setTextViewTextSize(
                R.id.widget_timer,
                TypedValue.COMPLEX_UNIT_DIP,
                layout.heading,
            )
        }
    }
}
