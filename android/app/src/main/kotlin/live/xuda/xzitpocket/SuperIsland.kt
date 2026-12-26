package live.xuda.xzitpocket

import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import java.io.IOException
import java.util.concurrent.atomic.AtomicLong
import org.json.JSONObject

/** Optional HyperOS presentation of a regular notification. SystemUI chooses whether to show it. */
internal object SuperIsland {
    private val sequence = AtomicLong(System.currentTimeMillis() / 1000)

    // Only queried from a worker when opening reminder settings or posting to an opted-in device.
    val supported: Boolean by lazy {
        if (!Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)) return@lazy false
        try {
            val property = ProcessBuilder("/system/bin/getprop", "persist.sys.feature.island").start()
            property.inputStream.bufferedReader().use { it.readLine() in listOf("true", "1") }
        } catch (_: IOException) {
            false
        }
    }

    fun extras(
        context: Context,
        config: JSONObject,
        alarm: JSONObject,
        before: Boolean,
        now: Long,
        end: Long,
    ): Bundle {
        val icon = Icon.createWithResource(context, R.mipmap.nexio_schedule)
        val pictures = Bundle()
        for (key in listOf("app_icon", "app_icon_dark", "small", "small_dark")) {
            pictures.putParcelable("miui.focus.pic_$key", icon)
        }
        val link =
            Intent(context, MainActivity::class.java)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .toUri(Intent.URI_INTENT_SCHEME)
        val params =
            islandParams(
                course = alarm.optString("courseTitle", alarm.optString("title")),
                room = alarm.optString("room"),
                description = alarm.optString("body"),
                before = before,
                now = now,
                end = end,
                sequence = sequence.incrementAndGet(),
                left = config.optInt("left"),
                right = config.optInt("right", 1),
                aod = config.optInt("aod"),
                glow = config.optBoolean("glow"),
                link = link,
                label = { config.optString(it) },
            )
        return Bundle().apply {
            putBundle("miui.focus.pics", pictures)
            putString("miui.focus.param", JSONObject().put("param_v2", JSONObject(params)).toString())
        }
    }
}

/** The small and expanded cards use the same absolute deadline, including after a delayed alarm. */
internal fun islandParams(
    course: String,
    room: String,
    description: String,
    before: Boolean,
    now: Long,
    end: Long,
    sequence: Long,
    left: Int,
    right: Int,
    aod: Int,
    glow: Boolean,
    link: String,
    label: (String) -> String,
): Map<String, Any> {
    fun caption(slot: Int) =
        when (slot) {
            1 -> room.ifBlank { course }
            2 -> label("minutes").replace("%d", ((end - now + 59999) / 60000).toString())
            else -> course
        }
    fun text(title: String) =
        mapOf("title" to title, "content" to "", "narrowFont" to false, "showHighlightColor" to false)
    val timer =
        mapOf("timerType" to -1, "timerWhen" to end, "timerTotal" to 0, "timerSystemCurrent" to now)
    val countdown = !before || right == 2
    val expanded =
        buildMap {
            put("templateNo", 2)
            put(
                "imageTextInfoLeft",
                mapOf("type" to 1, "textInfo" to text(if (before) caption(left) else label("inClass"))),
            )
            put("textInfo", text(if (countdown) "" else caption(right)) + ("frontTitle" to ""))
            if (countdown) {
                put(
                    "sameWidthDigitInfo",
                    mapOf(
                        "content" to label(if (before) "starts" else "ends"),
                        "showHighlightColor" to false,
                        "timerInfo" to timer,
                    ),
                )
            }
        }
    val small =
        mapOf("type" to 1, "pic" to "miui.focus.pic_small", "picDark" to "miui.focus.pic_small_dark")
    return mapOf(
        "business" to "course_reminder",
        "protocol" to 1,
        "enableFloat" to before,
        "islandFirstFloat" to !before,
        "updatable" to true,
        "outEffectSrc" to if (glow) "outer_glow" else "",
        "reopen" to "reopen",
        "sequence" to sequence,
        "aodTitle" to caption(aod),
        "baseInfo" to
            mapOf("type" to 2, "title" to course, "content" to description, "showDivider" to true),
        "picInfo" to mapOf("type" to 1, "pic" to ""),
        "hintInfo" to
            mapOf(
                "type" to 2,
                "content" to label(if (before) "upcoming" else "untilEnd"),
                "title" to "",
                "timerInfo" to timer,
                "subContent" to label("location"),
                "subTitle" to room,
                "actionInfo" to
                    mapOf(
                        "actionTitle" to label("schedule"),
                        "actionIntentType" to 1,
                        "actionIntent" to link,
                    ),
            ),
        "param_island" to
            mapOf(
                "islandProperty" to 1,
                "islandTimeout" to 3600,
                "bigIslandArea" to expanded,
                "smallIslandArea" to mapOf("picInfo" to small),
            ),
    )
}
