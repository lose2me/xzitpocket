package live.xuda.xzitpocket

import java.time.Instant
import java.time.ZoneId
import org.json.JSONObject

/** Use civil day boundaries, including short and long daylight-saving days. */
internal class WidgetDay(
    val now: Long,
    transitions: LongArray,
    zone: ZoneId = ZoneId.systemDefault(),
) {
    val date = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
    private val start = date.atStartOfDay(zone).toInstant().toEpochMilli()
    private val midnight = date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
    val tomorrow = transitions.any { it in start..now }
    val next = transitions.filter { it > now && it < midnight }.minOrNull() ?: midnight

    fun offset(kind: Int, column: Int) =
        when (kind) {
            2 -> column
            1 -> 0
            else -> if (tomorrow) 1 else 0
        }

    companion object {
        fun from(config: JSONObject?, now: Long): WidgetDay {
            val times = config?.optJSONArray("tomorrowAt")
            return WidgetDay(
                now,
                if (times == null) longArrayOf()
                else LongArray(times.length()) { times.optLong(it) },
            )
        }
    }
}
