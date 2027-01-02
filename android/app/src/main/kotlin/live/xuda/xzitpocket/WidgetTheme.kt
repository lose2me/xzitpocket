package live.xuda.xzitpocket

import android.app.WallpaperColors
import android.app.WallpaperManager
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import kotlin.math.roundToInt
import org.json.JSONObject

/** Resolve appearance and wallpaper once per face, including all launcher sizes. */
internal class WidgetTheme(c: Context, snapshot: WidgetSnapshot, kind: Int) {
    private val name = when (kind) {
        0 -> "schedule"
        1 -> "compact"
        2 -> "pair"
        else -> "upcoming"
    }
    private val config = snapshot.config
    private val style = config.optJSONObject("faces")?.optJSONObject(name) ?: config
    val scale = style.optDouble("scale", config.optDouble("scale", 1.0)).toFloat()
    private val photo = style.optString("image")
    private val hideAtNight = photo.isNotEmpty() && style.optBoolean("hideDarkPhoto")
    private val hidden = hideAtNight && autoNight(c, 255)
    // Android 12+ can reapply day/night values in the launcher without waking the app.
    private val adaptive = hideAtNight && Build.VERSION.SDK_INT >= 31
    private val background = if (hidden && !adaptive) null else snapshot.background(c, photo)
    private val alpha =
        (255 * style.optDouble("opacity", config.optDouble("opacity", 1.0))).roundToInt().coerceIn(0, 255)
    private val night =
        when (style.optInt("theme", config.optInt("theme"))) {
            1 -> false
            2 -> true
            else -> if (adaptive) false else autoNight(c, alpha)
        }
    val shadow = night && alpha < 128
    private val palette =
        if (config.optBoolean("monet") && Build.VERSION.SDK_INT >= 31)
            SystemPalette(c, night).colors
        else null
    private val panel = palette?.get("surfaceContainer") ?: when {
        night -> 0xff1a1a1a.toInt()
        kind == 3 -> Color.WHITE
        else -> 0xfff7f7f7.toInt()
    }
    private val custom = style.optLong("ink").toInt().takeIf { it != 0 }
    val text = custom ?: palette?.get("onSurface")
        ?: if (night) 0xffeeeeee.toInt() else 0xff1a1a1a.toInt()
    private val onPhoto = background != null
    val heading = palette?.get("onSurface")?.takeIf { custom == null } ?: secondary(0x77)
    val tint = secondary(0x55)
    val startColor = secondary(0x88)
    val emptyColor = secondary(0x99)
    val accent = custom ?: palette?.get("primary")
        ?: if (night) 0xff42a5f5.toInt() else 0xff2196f3.toInt()

    private fun secondary(opacity: Int): Int {
        if (custom != null || alpha < 128) return text
        return palette?.get("onSurfaceVariant")
            ?: ((opacity shl 24) or if (night) 0xffffff else 0)
    }

    fun surface(views: RemoteViews, active: Boolean, mini: Boolean) {
        val fill = when {
            palette != null -> palette.getValue(if (active) "primaryContainer" else "surfaceContainerLow")
            active && onPhoto -> if (night) 0xff253b4c.toInt() else 0xffd6ecfd.toInt()
            active -> 0xff2196f3.toInt()
            night -> 0xff262626.toInt()
            else -> Color.WHITE
        }
        val opacity = when {
            onPhoto -> if (palette == null) .60 else .82
            active && palette == null -> .10
            else -> 1.0
        }
        if (mini) views.setImageViewResource(R.id.widget_row_surface, R.drawable.widget_row_small)
        if (hideAtNight && Build.VERSION.SDK_INT >= 31) {
            val dark = if (active) 0xff253b4c.toInt() else 0xff262626.toInt()
            views.setColorInt(R.id.widget_row_surface, "setColorFilter", fill, dark)
        } else {
            views.setInt(R.id.widget_row_surface, "setColorFilter", fill)
        }
        views.setInt(R.id.widget_row_surface, "setImageAlpha", (opacity * alpha).roundToInt())
    }

    fun ink(views: RemoteViews, view: Int, color: Int) {
        if (hideAtNight && Build.VERSION.SDK_INT >= 31)
            views.setColorInt(view, "setTextColor", color, Color.WHITE)
        else views.setTextColor(view, if (hidden) Color.WHITE else color)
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

    fun color(item: JSONObject): Int {
        if (palette == null || !item.has("courseTone")) return item.optLong("color", 0xff3482ff).toInt()
        val role = when (item.getInt("courseTone")) {
            0 -> "primary"
            1 -> "secondary"
            else -> "tertiary"
        }
        return palette.getValue(role)
    }

    // Older launchers ignore the XML outline. Crop in source pixels so even
    // tablet sizes fit in the original bitmap budget without an upscaled copy.
    private fun Bitmap.roundedPhoto(widthDp: Int, heightDp: Int): Bitmap {
        val targetWidth = widthDp.coerceAtLeast(1)
        val targetHeight = heightDp.coerceAtLeast(1)
        val scale = minOf(width.toFloat() / targetWidth, height.toFloat() / targetHeight)
        val w = (targetWidth * scale).roundToInt().coerceAtLeast(1)
        val h = (targetHeight * scale).roundToInt().coerceAtLeast(1)
        val crop = Matrix()
        crop.setTranslate((w - width) / 2f, (h - height) / 2f)
        val photo = BitmapShader(this, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        photo.setLocalMatrix(crop)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { shader = photo }
        val result = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val radius = 20f * scale
        Canvas(result).drawRoundRect(0f, 0f, w.toFloat(), h.toFloat(), radius, radius, paint)
        return result
    }

    fun backdrop(views: RemoteViews, width: Int, height: Int) {
        if (background != null) {
            val image = if (Build.VERSION.SDK_INT >= 31) background else background.roundedPhoto(width, height)
            views.setImageViewBitmap(R.id.widget_photo, image)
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
    }
}
