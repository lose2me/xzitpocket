package com.haooz.chedule.data.platform

import com.haooz.chedule.data.holiday.HolidayEntry
import com.haooz.chedule.data.util.optJsonArray
import com.haooz.chedule.data.util.optString
import com.haooz.chedule.data.util.parseJsonObject
import kotlinx.datetime.LocalDate
import kotlinx.serialization.json.JsonObject

data class SchoolCalendarYear(val firstDate: LocalDate, val lastDate: LocalDate, val entries: List<HolidayEntry>)

object XzitControl {
    private const val BASE = "https://con.xuda.live"
    const val ANDROID_APP_ID = "live.xuda.xzitpocket"
    const val RELEASE_URL = "$BASE/api/v1/app/release"
    const val CALENDAR_URL = "$BASE/api/v1/school-calendar"

    private val downloadHost = Regex("""^https://(?:con\.xuda\.live|xuda\.live)(?::443)?(?:[/?#]|$)""", RegexOption.IGNORE_CASE)

    fun isReleaseDownloadUrl(url: String): Boolean = downloadHost.containsMatchIn(url) &&
        url.none { it.isWhitespace() || it == '\\' || it.isISOControl() }

    fun parseRelease(json: String): UpdateRelease? {
        val payload = parseJsonObject(json)
        val version = payload.optString("latestVersion").trim()
        val url = payload.optString("downloadUrl").trim()
        if (!version.matches(Regex("""[0-9][0-9A-Za-z._+\-]{0,63}""")) || !isReleaseDownloadUrl(url)) return null
        return UpdateRelease(version, version, payload.optString("changelog"), url, url, payload.optString("updatedAt"))
    }

    /** Maps the campus calendar to the schedule engine. Null means the server did not publish this year. */
    fun parseCalendarYear(json: String, year: Int): SchoolCalendarYear? {
        val days = requireNotNull(parseJsonObject(json).optJsonArray("days"))
        val dates = mutableSetOf<LocalDate>()
        val entries = days.mapNotNull { item ->
            require(item is JsonObject)
            val date = LocalDate.parse(item.optString("date"))
            require(dates.add(date))
            val adjustment = item.optString("adjustment").trim()
            val name = item.optString("name")
            if (date.year != year || adjustment.isEmpty()) return@mapNotNull null
            if (adjustment == "/") {
                HolidayEntry(date = date.toString(), name = name, type = HolidayEntry.TYPE_HOLIDAY)
            } else {
                require(adjustment.matches(Regex("""[0-9]{8}""")))
                val followDate = LocalDate.parse(adjustment.take(4) + "-" + adjustment.substring(4, 6) + "-" + adjustment.takeLast(2))
                HolidayEntry(date = date.toString(), name = name, type = HolidayEntry.TYPE_WORKSWAP, followDate = followDate.toString())
            }
        }
        val yearDates = dates.filter { it.year == year }
        val firstDate = yearDates.minOrNull() ?: return null
        return SchoolCalendarYear(firstDate, yearDates.max(), entries)
    }
}
