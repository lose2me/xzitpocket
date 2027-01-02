package live.xuda.xzitpocket

import android.R.color
import android.appwidget.AppWidgetHostView
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.BitmapDrawable
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.Chronometer
import android.widget.ImageView
import android.widget.TextView
import androidx.test.platform.app.InstrumentationRegistry
import java.time.LocalDate
import java.time.ZoneId
import java.util.concurrent.FutureTask
import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

/** Inflate real RemoteViews on the device, without binding or replacing any home-screen widgets. */
class WidgetIntegrationTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val day = LocalDate.of(2026, 12, 31)
    private val now = day.atTime(0, 10).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    @Test
    fun systemPaletteResolvesTheRequestedModeIndependentlyOfDeviceBrightness() {
        if (Build.VERSION.SDK_INT < 31) return
        val light = SystemPalette(context, false).colors
        val dark = SystemPalette(context, true).colors
        fun check(role: String, lightId: Int, darkId: Int) {
            assertEquals(context.getColor(lightId), light.getValue(role))
            assertEquals(context.getColor(darkId), dark.getValue(role))
        }
        if (Build.VERSION.SDK_INT >= 34) {
            check("primary", color.system_primary_light, color.system_primary_dark)
            check(
                "secondaryContainer",
                color.system_secondary_container_light,
                color.system_secondary_container_dark,
            )
            check(
                "tertiaryContainer",
                color.system_tertiary_container_light,
                color.system_tertiary_container_dark,
            )
        } else {
            check("primary", color.system_accent1_600, color.system_accent1_200)
            check(
                "secondaryContainer",
                color.system_accent2_100,
                color.system_accent2_700,
            )
            check(
                "tertiaryContainer",
                color.system_accent3_100,
                color.system_accent3_700,
            )
        }
    }

    @Test
    fun courseTonesUseTheRequestedPaletteOnlyWhenAvailable() {
        val customColor = 0xff112233.toInt()
        for (night in listOf(false, true)) {
            val item = JSONObject().put("color", customColor).put("courseTone", 0)
            val data = snapshot(night = night)
            assertEquals(customColor, WidgetTheme(context, data, 0).color(item))
            data.config.put("monet", true)
            val theme = WidgetTheme(context, data, 0)
            val palette = if (Build.VERSION.SDK_INT >= 31) SystemPalette(context, night).colors else null
            for ((tone, role) in listOf("primary", "secondary", "tertiary").withIndex()) {
                item.put("courseTone", tone)
                assertEquals(palette?.get(role) ?: customColor, theme.color(item))
            }
            item.remove("courseTone")
            assertEquals(customColor, theme.color(item))
        }
    }

    private fun lesson(title: String, minutes: Int, agenda: Boolean = false): JSONObject {
        val start = now + minutes * 60000L
        val date = java.time.Instant.ofEpochMilli(start).atZone(ZoneId.systemDefault())
        return JSONObject()
            .put("date", date.toLocalDate().toString())
            .put("start", date.toLocalTime().toString())
            .put("finish", date.plusMinutes(45).toLocalTime().toString())
            .put("begin", start)
            .put("end", start + 45 * 60000)
            .put("compactTitle", title)
            .put("compactRoom", "A102")
            .put("teacher", "Lin")
            .put("course", !agenda)
            .put("agenda", agenda)
    }

    private fun snapshot(
        exact: Boolean = true,
        time: Long = now,
        night: Boolean = false,
    ): WidgetSnapshot {
        val events =
            JSONArray()
                .put(lesson("Tomorrow", 1500))
                .put(lesson("Later", 75))
                .put(lesson("Current", -15))
                .put(lesson("Ended", -60))
                .put(lesson("Exam", 45, true))
        val config =
            JSONObject()
                .put("hideFinished", false)
                .put("agenda", true)
                .put("teacher", false)
                .put("theme", if (night) 2 else 1)
                .put("opacity", if (night) 0.15 else 1.0)
                .put("labels", JSONObject().put("inClass", "Live"))
        return WidgetSnapshot(JSONObject().put("events", events).put("widget", config), time, exact)
    }

    private fun render(
        data: WidgetSnapshot,
        kind: Int,
        width: Int,
        height: Int = 160,
        context: Context = this.context,
    ): View {
        val task = FutureTask {
            val host = AppWidgetHostView(context)
            val layout = WidgetRenderer(context, data, kind).render(width, height, 4176)
            val view = layout.apply(context, host)
            val density = context.resources.displayMetrics.density
            fun size(dp: Int) =
                View.MeasureSpec.makeMeasureSpec(
                    (dp * density).roundToInt(),
                    View.MeasureSpec.EXACTLY,
                )
            view.measure(size(width), size(height))
            view.layout(0, 0, view.measuredWidth, view.measuredHeight)
            view
        }
        instrumentation.runOnMainSync(task)
        return task.get()
    }

    @Test
    fun currentClassCountsDownInWideRowsAndIsRemovedAtItsEnd() {
        val before = SystemClock.elapsedRealtime()
        val view = render(snapshot(), 3, 340)
        val title = view.findViewById<TextView>(R.id.widget_title)
        assertEquals("Current", title.text.toString())
        assertTrue(title.width > 0 && title.height > 0)
        val remaining = view.findViewById<TextView>(R.id.widget_remaining).text
        assertEquals("还有2节课", remaining.toString())
        val timer = view.findViewById<Chronometer>(R.id.widget_timer)
        assertEquals(View.VISIBLE, timer.visibility)
        assertTrue(timer.isCountDown)
        assertTrue(timer.base - 30 * 60000 in before..SystemClock.elapsedRealtime())
        val atEnd = render(snapshot(time = now + 30 * 60000), 3, 340)
        assertEquals("Exam", atEnd.findViewById<TextView>(R.id.widget_title).text.toString())
        assertEquals(View.GONE, atEnd.findViewById<Chronometer>(R.id.widget_timer).visibility)
    }

    @Test
    fun compactAndInexactWidgetsKeepTheLabelAndRespectTeacherPrivacy() {
        for ((width, exact) in listOf(132 to true, 340 to false)) {
            val view = render(snapshot(exact, night = true), 3, width)
            val subtitle = view.findViewById<TextView>(R.id.widget_subtitle).text.toString()
            val times = view.findViewById<TextView>(R.id.widget_times)
            assertTrue(times.contentDescription.toString().startsWith("Live "))
            assertEquals("A102", subtitle)
            assertFalse(subtitle, subtitle.contains("Lin"))
            assertEquals(View.GONE, view.findViewById<Chronometer>(R.id.widget_timer).visibility)
        }
    }

    @Test
    fun squareWidgetOmitsTheActiveDotAndKeepsFutureCoursesInOrder() {
        fun at(offset: Int): View {
            val events = JSONArray()
                .put(lesson("Next", 70).put("color", Color.GREEN))
                .put(lesson("First", 10).put("color", Color.RED))
            val prefs = JSONObject()
                .put("weekdays", JSONArray(listOf("M", "T", "W", "Th", "F", "S", "Su")))
                .put("weekTitles", JSONObject().put(day.toString(), "W2"))
            val data = JSONObject().put("events", events).put("widget", prefs)
            return render(WidgetSnapshot(data, now + offset * 60000L, true), 3, 160)
        }

        fun indicators(view: View) =
            (view.findViewById<ImageView>(R.id.widget_dots).drawable as BitmapDrawable).bitmap
        val early = at(0)
        assertEquals("Th", early.findViewById<TextView>(R.id.widget_heading).text.toString())
        assertEquals("W2", early.findViewById<TextView>(R.id.widget_week).text.toString())
        val all = indicators(early)
        val y = all.height / 2
        assertEquals(Color.RED, all.getPixel(y, y))
        assertEquals(Color.GREEN, all.getPixel(all.width - 1 - y, y))
        val next = indicators(at(10))
        assertEquals(next.width, next.height)
        assertEquals(Color.GREEN, next.getPixel(y, y))
        val last = at(70)
        assertEquals(View.GONE, last.findViewById<ImageView>(R.id.widget_dots).visibility)
        assertEquals("没有其他课程", last.findViewById<TextView>(R.id.widget_remaining).text.toString())
    }

    @Test
    fun resizedStripShowsTheClassEvenWhenFiveLinesDoNotFit() {
        val view = render(snapshot(), 3, 300, 70)
        assertNull(view.findViewById<View>(R.id.widget_footer))
        assertEquals("Current", view.findViewById<TextView>(R.id.widget_title).text.toString())
    }

    @Test
    fun perFacePhotoThemeAndOuterPaddingAreAppliedOnTheLauncher() {
        val source = Bitmap.createBitmap(688, 320, Bitmap.Config.ARGB_8888)
        source.eraseColor(Color.RED)
        val name = "widget-${java.util.UUID.randomUUID()}.png"
        val file = context.getFileStreamPath(name)
        try {
            file.outputStream().use { source.compress(Bitmap.CompressFormat.PNG, 100, it) }
            val data = snapshot()
            val style =
                JSONObject().put("theme", 2).put("scale", 1.2).put("opacity", .6).put("image", name)
            data.config.put("faces", JSONObject().put("schedule", style)).put("padding", 2)
            val view = render(data, 0, 360)
            val picture = view.findViewById<ImageView>(R.id.widget_photo)
            assertEquals(View.VISIBLE, picture.visibility)
            if (Build.VERSION.SDK_INT >= 31) {
                assertTrue(picture.clipToOutline)
                picture.draw(Canvas()) // View assigns its background bounds at draw time.
                val outline = android.graphics.Outline()
                picture.outlineProvider.getOutline(picture, outline)
                assertTrue(outline.canClip() && !outline.isEmpty)
                assertEquals(20f * context.resources.displayMetrics.density, outline.radius, .5f)
            } else {
                // Software draw observes the mask sent to pre-Android 12 launchers.
                val pixels = Bitmap.createBitmap(picture.width, picture.height, Bitmap.Config.ARGB_8888)
                picture.draw(Canvas(pixels))
                val right = pixels.width - 1
                val bottom = pixels.height - 1
                for (x in listOf(0, right)) {
                    for (y in listOf(0, bottom)) assertEquals(0, Color.alpha(pixels.getPixel(x, y)))
                }
                assertEquals(153, Color.alpha(pixels.getPixel(right / 2, 0)))
                assertEquals(255, Color.red(pixels.getPixel(right / 2, bottom / 2)))
                pixels.recycle()
            }
            assertNotNull(picture.drawable)
            assertEquals(153, picture.imageAlpha)
            assertEquals(
                (8 * context.resources.displayMetrics.density).roundToInt(),
                view.paddingTop,
            )
            assertEquals(
                View.GONE,
                render(data, 1, 158).findViewById<View>(R.id.widget_photo).visibility,
            )
        } finally {
            file.delete()
            source.recycle()
        }
    }

    @Test
    fun resizingPhotoKeepsTheCenterAndNeverEnlargesTheRemoteBitmap() {
        val source = Bitmap.createBitmap(688, 320, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(source)
        val paint = android.graphics.Paint()
        canvas.drawColor(Color.RED)
        paint.color = Color.GREEN
        canvas.drawRect(0f, 0f, 184f, 320f, paint)
        paint.color = Color.BLUE
        canvas.drawRect(504f, 0f, 688f, 320f, paint)
        val name = "widget-${java.util.UUID.randomUUID()}.png"
        val file = context.getFileStreamPath(name)
        try {
            file.outputStream().use { source.compress(Bitmap.CompressFormat.PNG, 100, it) }
            val data = snapshot()
            data.config.put("image", name).put("opacity", 1.0)
            fun check(width: Int, height: Int, left: Int, right: Int) {
                val photo = render(data, 0, width, height).findViewById<ImageView>(R.id.widget_photo)
                val bitmap = (photo.drawable as BitmapDrawable).bitmap
                assertTrue(bitmap.byteCount <= source.byteCount)
                val pixels = Bitmap.createBitmap(photo.width, photo.height, Bitmap.Config.ARGB_8888)
                photo.draw(Canvas(pixels))
                val y = photo.height / 2
                assertEquals(left, pixels.getPixel(photo.width / 10, y))
                assertEquals(Color.RED, pixels.getPixel(photo.width / 2, y))
                assertEquals(right, pixels.getPixel(photo.width * 9 / 10, y))
                pixels.recycle()
            }
            check(344, 160, Color.GREEN, Color.BLUE)
            check(160, 160, Color.RED, Color.RED)
            check(640, 220, Color.GREEN, Color.BLUE)
        } finally {
            file.delete()
            source.recycle()
        }
    }

    @Test
    fun launcherCanSwitchToBlackWithoutLosingTheImageOrCustomInk() {
        val name = "widget-${java.util.UUID.randomUUID()}.png"
        val file = context.getFileStreamPath(name)
        val picture = Bitmap.createBitmap(8, 8, Bitmap.Config.ARGB_8888)
        picture.eraseColor(Color.RED)
        try {
            file.outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
            val data = snapshot()
            val style = JSONObject()
                .put("theme", 1).put("image", name).put("hideDarkPhoto", true)
                .put("opacity", 1.0).put("ink", 0xff123456L)
            data.config.put("faces", JSONObject().put("schedule", style))
            fun check(dark: Boolean) {
                val override = Configuration()
                override.uiMode = if (dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
                val themed = context.createConfigurationContext(override)
                val view = render(data, 0, 360, context = themed)
                val expected = if (dark) Color.WHITE else 0xff123456.toInt()
                assertEquals(expected, view.findViewById<TextView>(R.id.widget_title).currentTextColor)
                assertEquals(expected, view.findViewById<TextView>(R.id.widget_heading).currentTextColor)
                val photo = view.findViewById<ImageView>(R.id.widget_photo)
                if (photo.visibility == View.VISIBLE) {
                    val pixels = Bitmap.createBitmap(photo.width, photo.height, Bitmap.Config.ARGB_8888)
                    photo.draw(Canvas(pixels))
                    assertEquals(if (dark) Color.BLACK else Color.RED, pixels.getPixel(photo.width / 2, photo.height / 2))
                    pixels.recycle()
                } else assertTrue(dark)
            }
            check(false)
            check(true)
            check(false)
        } finally {
            file.delete()
            picture.recycle()
        }
    }

    private fun dayWithLessons(monet: Boolean = false): WidgetSnapshot {
        val events = JSONArray()
            .put(lesson("英语口语", 0))
            .put(lesson("离散数学", 70).put("section", "第1-2节"))
            .put(lesson("大学物理", 130))
        val prefs = JSONObject()
            .put("theme", 1)
            .put("monet", monet)
            .put("weekdays", JSONArray(listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")))
            .put("weekTitles", JSONObject().put(day.toString(), "第1周"))
        val root = JSONObject().put("widget", prefs).put("events", events)
        return WidgetSnapshot(root, now, false)
    }

    private fun assertComplete(view: View, id: Int): TextView {
        val text = view.findViewById<TextView>(id)
        assertEquals(text.text.toString(), View.VISIBLE, text.visibility)
        assertTrue(text.text.toString(), text.height >= text.layout.height)
        assertTrue(text.text.toString(), text.width > 0)
        for (line in 0 until text.lineCount) assertEquals(text.text.toString(), 0, text.layout.getEllipsisCount(line))
        return text
    }

    @Test
    fun wideCardHighlightsTheCurrentLessonAndRetainsTheNextPeriod() {
        val view = render(dayWithLessons(), 0, 344)
        val column = view.findViewById<android.view.ViewGroup>(R.id.widget_today)
        assertEquals("今日 / 周四", assertComplete(view, R.id.widget_heading).text.toString())
        assertEquals("第1周", assertComplete(view, R.id.widget_week).text.toString())
        assertEquals(3, column.childCount)
        val current = column.getChildAt(1)
        val next = column.getChildAt(2)
        assertEquals(26, current.findViewById<ImageView>(R.id.widget_row_surface).imageAlpha)
        assertEquals(255, next.findViewById<ImageView>(R.id.widget_row_surface).imageAlpha)
        assertEquals("00:10", assertComplete(current, R.id.widget_times).text.toString())
        assertEquals("00:55", assertComplete(current, R.id.widget_finish).text.toString())
        assertEquals("00:55 下课", assertComplete(current, R.id.widget_status).text.toString())
        assertEquals("A102｜Lin", assertComplete(current, R.id.widget_subtitle).text.toString())
        assertEquals("第1-2节｜A102｜Lin", assertComplete(next, R.id.widget_subtitle).text.toString())
        assertEquals(View.GONE, next.findViewById<View>(R.id.widget_status).visibility)
    }

    @Test
    fun compactFaceKeepsRoomAndTimeWithoutClippingAndSupportsDynamicColors() {
        for (kind in listOf(1, 2)) {
            val width = if (kind == 1) 160 else 344
            val view = render(dayWithLessons(monet = true), kind, width)
            assertEquals("英语口语", assertComplete(view, R.id.widget_title).text.toString())
            assertEquals("00:10-00:55", assertComplete(view, R.id.widget_stacked_time).text.toString())
            assertEquals("A102｜Lin", assertComplete(view, R.id.widget_subtitle).text.toString())
            val surface = view.findViewById<ImageView>(R.id.widget_row_surface)
            if (Build.VERSION.SDK_INT >= 31) assertEquals(255, surface.imageAlpha)
        }
    }

    @Test
    fun shortTabletSlotsPrioritizeACompleteLesson() {
        val snapshot = dayWithLessons()
        val view = render(snapshot, 0, 344, 92)
        val column = view.findViewById<android.view.ViewGroup>(R.id.widget_today)
        assertEquals(2, column.childCount)
        assertComplete(view, R.id.widget_title)
        assertComplete(view, R.id.widget_subtitle)
        val square = render(snapshot, 3, 110, 106)
        assertComplete(square, R.id.widget_title)
        assertComplete(square, R.id.widget_times)
        assertComplete(square, R.id.widget_subtitle)
        assertEquals(View.GONE, square.findViewById<View>(R.id.widget_footer).visibility)
    }

    @Test
    fun bothTimesStayVisibleWhenLargerTextReducesEachColumnToOneCourse() {
        val snapshot = dayWithLessons()
        val config = Configuration(context.resources.configuration).apply { fontScale = 1.8f }
        val large = context.createConfigurationContext(config)
        for ((kind, width) in listOf(1 to 160, 2 to 344)) {
            val host = render(snapshot, kind, width, 160, large)
            assertEquals("英语口语", assertComplete(host, R.id.widget_title).text.toString())
            assertEquals("00:10-00:55", assertComplete(host, R.id.widget_stacked_time).text.toString())
        }
    }

    @Test
    fun extraLargeTextKeepsBothTimesAndTheRoomInAnOverview() {
        val snapshot = dayWithLessons()
        val config = Configuration(context.resources.configuration).apply { fontScale = 1.8f }
        val large = context.createConfigurationContext(config)
        for ((width, height) in listOf(110 to 106, 160 to 160)) {
            val host = render(snapshot, 3, width, height, large)
            assertEquals("英语口语", assertComplete(host, R.id.widget_title).text.toString())
            assertEquals("00:10-00:55", assertComplete(host, R.id.widget_times).text.toString())
            assertEquals("A102", assertComplete(host, R.id.widget_subtitle).text.toString())
        }
    }

    @Test
    fun aPartialFaceInheritsGlobalTransparencyAndTextSize() {
        val snapshot = dayWithLessons()
        snapshot.config.put("scale", 1.2).put("opacity", 0)
            .put("faces", JSONObject().put("schedule", JSONObject().put("theme", 2)))
        val view = render(snapshot, 0, 344)
        assertEquals(0, view.findViewById<ImageView>(R.id.widget_backdrop).imageAlpha)
        assertEquals(0, view.findViewById<ImageView>(R.id.widget_row_surface).imageAlpha)
        val theme = WidgetTheme(context, snapshot, 0)
        assertEquals(1.2f, theme.scale, 0.001f)
        assertTrue(theme.shadow)
    }

    @Test
    fun noClassesAndAllClassesFinishedHaveDifferentMessages() {
        val events = JSONArray()
        val root = JSONObject().put("events", events)
        fun message() = WidgetSnapshot(root, now, false).emptyMessage(day)
        assertEquals("今日无课", message())
        events.put(lesson("早课", 0).put("end", now))
        assertEquals("今日课程已上完", message())
        val config = JSONObject().put("emptyDays", JSONObject().put(day.toString(), "放假"))
        root.put("widget", config)
        assertEquals("放假", message())
    }

    @Test
    fun twoColumnsSplitAtLocalMidnightWithoutDuplicatingAnOvernightClass() {
        val view = render(snapshot(), 2, 514, 260)
        fun first(id: Int) =
            view.findViewById<View>(id).findViewById<TextView>(R.id.widget_title).text.toString()
        assertEquals("Current", first(R.id.widget_today))
        assertEquals("Tomorrow", first(R.id.widget_tomorrow))
    }
}
