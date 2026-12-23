package live.xuda.xzitpocket

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.text.TextPaint
import android.text.TextUtils
import java.time.LocalDate
import org.json.JSONArray
import org.json.JSONObject

/**
 * A read-only view of two civil days. Android checks the caller's runtime permission before
 * query(). The device owner's switch is independent of that permission and is deliberately outside
 * restorable app data.
 */
class CourseProvider : ContentProvider() {
    override fun onCreate() = true

    private fun endpoint(uri: Uri): String {
        val key = uri.path?.removePrefix("/")
        require(key in routes) { "Unknown course endpoint" }
        return requireNotNull(key)
    }

    override fun getType(uri: Uri): String {
        val suffix = if (endpoint(uri) == "state") ".state" else ""
        return "vnd.android.cursor.dir/vnd.${context?.packageName}.course$suffix"
    }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val app = requireNotNull(context)
        if (!enabled(app)) throw SecurityException("Course access is disabled")
        require(selection == null && selectionArgs == null && sortOrder == null) {
            "Queries support column projection only"
        }
        val route = endpoint(uri)
        val allowed = if (route == "state") stateColumns else columns
        val fields = projection?.toList() ?: allowed
        require(
            fields.isNotEmpty() &&
                fields.size <= allowed.size &&
                fields.all { it in allowed } &&
                fields.distinct().size == fields.size
        ) {
            "Invalid projection"
        }
        val cursor = MatrixCursor(fields.toTypedArray())
        val root = Planner.snapshot(app)
        val now = System.currentTimeMillis()
        val query = root.optJSONObject("courseQuery") ?: JSONObject()
        val dates = query.optJSONObject("dates")
        val date = LocalDate.now()
        val at = dates?.optJSONObject(date.toString())?.optLong("tomorrowAt") ?: 0
        val next = route == "tomorrow" || (route != "today" && at in 1..now)
        val target = if (next) date.plusDays(1) else date
        val list =
            (root.optJSONArray("events") ?: JSONArray())
                .records()
                .filter { item ->
                    val carry = !next && item.optLong("begin") <= now && item.optLong("end") > now
                    item.optBoolean("course") &&
                        !item.optBoolean("agenda") &&
                        (carry || item.optString("date") == target.toString())
                }
                .toList()
        fun row(values: Map<String, Any>) {
            val current = cursor.newRow()
            for (field in fields) current.add(values.getValue(field))
        }
        if (route == "state") {
            val state = dates?.optJSONObject(target.toString())
            val day = query.optJSONArray("weekdays")?.optString(target.dayOfWeek.value - 1)
            val empty =
                when {
                    list.any { it.optLong("end") > now } -> ""
                    state?.has("empty") == true -> state.optString("empty")
                    next -> query.optString("tomorrow")
                    list.isNotEmpty() -> query.optString("finished")
                    else -> query.optString("today")
                }
            row(
                mapOf(
                    "title" to (day ?: target.toString()),
                    "week_text" to state?.optString("week").orEmpty(),
                    "empty_text" to empty,
                    "show_tomorrow" to if (next) 1 else 0,
                )
            )
        } else {
            val size = uri.getQueryParameter("size")
            val roomOnly =
                uri.getQueryParameter("loc_only")?.lowercase() in setOf("1", "true", "yes")
            val render = CourseRow(size, roomOnly, query.optString("remaining"))
            for (item in list) {
                if (route == "display" && item.optLong("end") <= now) continue
                row(render.values(item, now))
            }
        }
        cursor.setNotificationUri(
            app.contentResolver,
            uri.buildUpon().clearQuery().fragment(null).build(),
        )
        return cursor
    }

    private fun unsupported(): Nothing = throw UnsupportedOperationException("Read only")

    override fun insert(uri: Uri, values: ContentValues?): Uri = unsupported()

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = unsupported()

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int =
        unsupported()

    companion object {
        private val routes = listOf("today", "tomorrow", "display", "state")
        private val stateColumns = listOf("title", "week_text", "empty_text", "show_tomorrow")
        private val columns =
            listOf(
                "id",
                "name",
                "classroom",
                "teacher",
                "start_section",
                "end_section",
                "section_text",
                "start_time",
                "end_time",
                "color",
                "color_index",
                "is_now",
                "remaining",
                "row_bg",
                "sub_text",
                "sub_color",
                "remaining_text",
                "time_range",
                "location_teacher",
            )

        private fun prefs(c: Context) =
            c.getSharedPreferences("course-access", Context.MODE_PRIVATE)

        fun enabled(c: Context) = prefs(c).getBoolean("allow", false)

        fun access(c: Context, allow: Boolean?): Map<String, Any> {
            if (allow != null && enabled(c) != allow) {
                check(prefs(c).edit().putBoolean("allow", allow).commit())
                if (!allow) changed(c)
                Planner.request(c)
            }
            return mapOf("enabled" to enabled(c), "package" to c.packageName)
        }

        fun changed(c: Context) {
            for (name in routes) {
                c.contentResolver.notifyChange(
                    Uri.parse("content://${c.packageName}.courses/$name"),
                    null,
                    0,
                )
            }
        }
    }
}

/** Column names and design widths match the Android widget protocol. */
private class CourseRow(size: String?, onlyRoom: Boolean, private val remaining: String) {
    private val single = size == "single"
    private val small = size == "2x2"
    private val locationOnly = single || onlyRoom
    private val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG)

    private fun trim(text: String, width: Int, sp: Int): String {
        paint.textSize = sp.toFloat()
        return TextUtils.ellipsize(text, paint, width.toFloat(), TextUtils.TruncateAt.END)
            .toString()
    }

    private fun join(vararg data: String) = data.filter { it.isNotBlank() }.joinToString(" ")

    fun values(e: JSONObject, now: Long): Map<String, Any> {
        val start = e.optString("start")
        val finish = e.optString("finish")
        val section = e.optString("section")
        val name = e.optString("compactTitle")
        val room = e.optString("compactRoom")
        val teacher = e.optString("teacher")
        val minutes = minutesLeft(e.optLong("begin"), e.optLong("end"), now)
        val live = minutes > 0
        val width = if (live) 170 else 255
        val detail = if (locationOnly) room else join(room, teacher)
        return mapOf(
            "id" to e.optString("id"),
            "name" to
                when {
                    single -> trim(name, 360, 48)
                    small -> trim(name, 320, 38)
                    else -> trim(name, width, 14)
                },
            "classroom" to if (single) trim(room, 320, 38) else room,
            "teacher" to teacher,
            "start_section" to e.optInt("first"),
            "end_section" to e.optInt("last"),
            "section_text" to section,
            "start_time" to start,
            "end_time" to finish,
            "color" to "#%08X".format(e.optLong("color").toInt()),
            "color_index" to e.optInt("index", -1),
            "is_now" to if (live) 1 else 0,
            "remaining" to minutes,
            "row_bg" to if (live) "#1A2196F3" else "#14FFFFFF",
            "sub_text" to
                if (small) join(start, room) else trim(join(section, room, teacher), width, 12),
            "sub_color" to if (live) "#A7D0FF" else "#B3FFFFFF",
            "remaining_text" to if (live) remaining.replaceFirst("%d", minutes.toString()) else "",
            "time_range" to "$start - $finish",
            "location_teacher" to
                when {
                    single -> trim(detail, 320, 38)
                    small -> trim(detail, 320, 32)
                    else -> detail
                },
        )
    }
}

internal fun minutesLeft(start: Long, end: Long, now: Long): Long =
    if (start <= 0 || now < start || now >= end) 0 else (end - now + 59_999) / 60_000
