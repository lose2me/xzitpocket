package live.xuda.xzitpocket

import android.R.color
import android.appwidget.AppWidgetHostView
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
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
            val layout = CourseWidgets.render(context, data, kind, width, height, 4176)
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
        val summary = view.findViewById<TextView>(R.id.widget_heading).text.toString()
        assertTrue(summary, summary.endsWith("+2"))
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
            assertTrue(subtitle, subtitle.startsWith("Live"))
            assertFalse(subtitle, subtitle.contains("Lin"))
            assertEquals(View.GONE, view.findViewById<Chronometer>(R.id.widget_timer).visibility)
        }
    }

    @Test
    fun perFacePhotoThemeAndOuterPaddingAreAppliedOnTheLauncher() {
        val source = Bitmap.createBitmap(20, 20, Bitmap.Config.ARGB_8888)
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
            assertTrue(picture.clipToOutline)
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

    @Test
    fun twoColumnsSplitAtLocalMidnightWithoutDuplicatingAnOvernightClass() {
        val view = render(snapshot(), 2, 514, 260)
        fun first(id: Int) =
            view.findViewById<View>(id).findViewById<TextView>(R.id.widget_title).text.toString()
        assertEquals("Current", first(R.id.widget_today))
        assertEquals("Tomorrow", first(R.id.widget_tomorrow))
    }
}
