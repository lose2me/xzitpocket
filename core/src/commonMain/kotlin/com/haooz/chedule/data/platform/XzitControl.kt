package com.haooz.chedule.data.platform

import com.haooz.chedule.data.holiday.HolidayEntry
import com.haooz.chedule.data.holiday.HolidayManager
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.util.optJsonArray
import com.haooz.chedule.data.util.optString
import com.haooz.chedule.data.util.parseJsonObject
import kotlin.time.Clock
import kotlin.time.Duration.Companion.hours
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalTime
import kotlinx.serialization.json.JsonObject

data class SchoolCalendarYear(val firstDate: LocalDate, val lastDate: LocalDate, val entries: List<HolidayEntry>)

data class SchoolCalendarDay(val date: LocalDate, val name: String, val holiday: Boolean, val followDate: LocalDate?)

data class SchoolRoutine(
    val morning: Map<Int, String>,
    val afternoon: Map<Int, String>,
    val evening: Map<Int, String>,
)

object XzitControl {
    private const val BASE = "https://con.xuda.live"
    internal const val API = "$BASE/api/v1"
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

    suspend fun fetchRelease(): UpdateRelease? = campusAttempt {
        val response = createHttpService(HttpTimeouts(10, 10, 20)).get(RELEASE_URL)
        if (response.isSuccessful) parseRelease(response.text) else null
    }

    /** Maps the campus calendar to the schedule engine. Null means the server did not publish this year. */
    fun parseCalendarYear(json: String, year: Int): SchoolCalendarYear? {
        return parseCalendar(json).filter { it.date.year == year }.toCalendarYear()
    }

    fun parseCalendar(json: String): List<SchoolCalendarDay> {
        val days = requireNotNull(parseJsonObject(json).optJsonArray("days"))
        val dates = mutableSetOf<LocalDate>()
        return days.map { item ->
            require(item is JsonObject)
            val date = LocalDate.parse(item.optString("date"))
            require(dates.add(date))
            val adjustment = item.optString("adjustment").trim()
            val name = item.optString("name")
            val followDate = adjustment.takeUnless { it.isEmpty() || it == "/" }?.let {
                require(adjustment.matches(Regex("""[0-9]{8}""")))
                LocalDate.parse(it.take(4) + "-" + it.substring(4, 6) + "-" + it.takeLast(2))
            }
            SchoolCalendarDay(date, name, adjustment == "/", followDate)
        }.sortedBy(SchoolCalendarDay::date)
    }

    fun parseSchoolRoutine(json: String): SchoolRoutine? {
        data class Slot(val index: Int, val start: LocalTime, val end: LocalTime)
        val payload = parseJsonObject(json).optJsonArray("slots") ?: return null
        val slots = payload.map { item ->
            require(item is JsonObject)
            val index = item.optString("index").toInt()
            val start = LocalTime.parse(item.optString("start"))
            val end = LocalTime.parse(item.optString("end"))
            require(start < end && start.second == 0 && end.second == 0)
            Slot(index, start, end)
        }.sortedBy(Slot::index)
        if (slots.isEmpty() || slots.size > 30 || slots.withIndex().any { it.value.index != it.index + 1 } ||
            slots.zipWithNext().any { (first, second) -> first.end > second.start }
        ) return null
        val morning = slots.takeWhile { it.start < LocalTime(12, 0) }
        val afternoon = slots.drop(morning.size).takeWhile { it.start < LocalTime(17, 55) }
        val evening = slots.drop(morning.size + afternoon.size)
        if (listOf(morning, afternoon, evening).any { it.size > 6 }) return null
        fun times(group: List<Slot>) = group.mapIndexed { index, slot ->
            index + 1 to "${slot.start}-${slot.end}"
        }.toMap()
        return SchoolRoutine(times(morning), times(afternoon), times(evening))
    }
}

private fun List<SchoolCalendarDay>.toCalendarYear(): SchoolCalendarYear? {
    val firstDate = firstOrNull()?.date ?: return null
    val entries = mapNotNull { day ->
        when {
            day.holiday -> HolidayEntry(date = day.date.toString(), name = day.name, type = HolidayEntry.TYPE_HOLIDAY)
            day.followDate != null -> HolidayEntry(date = day.date.toString(), name = day.name, type = HolidayEntry.TYPE_WORKSWAP,
                followDate = day.followDate.toString())
            else -> null
        }
    }
    return SchoolCalendarYear(firstDate, last().date, entries)
}

object CampusSchoolCalendar {
    private val lock = Mutex()
    private val storage get() = AppStorage.store("campus_school_calendar")
    private val enabled = MutableStateFlow<Boolean?>(null)
    val autoSyncChanges = enabled.asStateFlow()

    fun isAutoSyncEnabled(): Boolean = storage.getBoolean("auto_sync", true)

    fun setAutoSyncEnabled(value: Boolean) {
        storage.edit { putBoolean("auto_sync", value) }
        enabled.value = value
    }

    fun publishedRoutine(): SchoolRoutine? =
        campusAttempt { XzitControl.parseSchoolRoutine(storage.getString("data", "")) }

    suspend fun load(force: Boolean = false): List<SchoolCalendarDay> = lock.withLock {
        val cached = campusAttempt { XzitControl.parseCalendar(storage.getString("data", "")) }
        val now = Clock.System.now().toEpochMilliseconds()
        if (!force && cached != null && now - storage.getLong("checked_at", 0L) in 0..1.hours.inWholeMilliseconds) {
            return@withLock cached
        }
        try {
            val response = createHttpService(HttpTimeouts(8, 8, 16)).get(XzitControl.CALENDAR_URL)
            if (!response.isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, response.code)
            val days = XzitControl.parseCalendar(response.text)
            if (days.isEmpty()) throw CampusFailure(CampusFailure.Kind.Empty)
            storage.edit {
                putString("data", response.text)
                putLong("checked_at", now)
            }
            days
        } catch (failure: Exception) {
            if (failure is kotlinx.coroutines.CancellationException) throw failure
            if (force || cached == null) throw failure
            cached
        }
    }

    suspend fun sync(scheduleId: String): Boolean {
        if (!isAutoSyncEnabled()) return false
        val days = campusAttempt { load() } ?: return false
        return apply(scheduleId, days)
    }

    fun apply(scheduleId: String, days: List<SchoolCalendarDay>): Boolean {
        if (!isAutoSyncEnabled()) return false
        val before = HolidayManager.getVersionFor(scheduleId)
        days.groupBy { it.date.year }.values.forEach { year ->
            year.toCalendarYear()?.let { HolidayManager.replaceSchoolCalendarYearFor(scheduleId, it) }
        }
        return before != HolidayManager.getVersionFor(scheduleId)
    }
}
