package live.xuda.xzitpocket

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.time.LocalDate
import org.json.JSONObject

/** Project the 47-day payload once for every size and instance on this launcher. */
internal class WidgetSnapshot(root: JSONObject, now: Long, val exact: Boolean) {
    val config = root.optJSONObject("widget") ?: JSONObject()
    val labels = config.optJSONObject("labels") ?: JSONObject()
    private val bitmaps = mutableMapOf<String, Bitmap?>()

    fun background(context: Context, name: String): Bitmap? {
        if (!name.matches(Regex("widget-[0-9a-f-]{36}[.]png"))) return null
        return bitmaps.getOrPut(name) {
            BitmapFactory.decodeFile(context.getFileStreamPath(name).path)
        }
    }

    val ready = root.has("events")
    val day = WidgetDay.from(config, now)
    private val hideFinished = config.optBoolean("hideFinished", true)
    private val days: Map<LocalDate, List<JSONObject>>

    init {
        val today = day.date
        val tomorrow = today.plusDays(1)
        val current = today.toString()
        val next = tomorrow.toString()
        val agenda = config.optBoolean("agenda", true)
        val rows = mutableMapOf<LocalDate, MutableList<JSONObject>>()
        for (item in root.optJSONArray("events")?.records().orEmpty()) {
            if (!agenda && item.optBoolean("agenda")) continue
            val future = item.optLong("end") > now
            if (!future && hideFinished) continue
            val date =
                when (item.optString("date")) {
                    current -> today
                    next -> tomorrow
                    else -> if (future && item.optLong("begin") <= now) today else continue
                }
            rows.getOrPut(date) { mutableListOf() }.add(item)
        }
        days = rows.mapValues { (_, items) -> items.sortedBy { it.optLong("begin") } }
    }

    fun visible(date: LocalDate, upcoming: Boolean): List<JSONObject> {
        val rows = days[date].orEmpty()
        return if (upcoming && !hideFinished) rows.filter { it.optLong("end") > day.now } else rows
    }

    fun inClass(item: JSONObject) =
        item.optBoolean("course") &&
            item.optLong("begin") <= day.now &&
            item.optLong("end") > day.now
}
