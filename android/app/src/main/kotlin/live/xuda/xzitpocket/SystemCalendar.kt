package live.xuda.xzitpocket

import android.Manifest
import android.content.ContentProviderOperation
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import java.time.ZoneId
import java.util.UUID
import org.json.JSONObject

/**
 * A local, app-specific calendar. Never select or alter a user's existing event by title/time. Each
 * sync stages its own generation before retiring events that belong to our previous generation.
 */
internal class SystemCalendar(
    private val context: Context,
    private val calendarName: String = context.packageName,
) {
    private val resolver = context.contentResolver
    private val owner = context.packageName
    private val zone = ZoneId.systemDefault().id

    fun missing() =
        listOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR).filter {
            context.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }

    private fun calendarId(): Long {
        val local = CalendarContract.ACCOUNT_TYPE_LOCAL
        val selection =
            "${Calendars.ACCOUNT_NAME}=? AND ${Calendars.ACCOUNT_TYPE}=? AND ${Calendars.NAME}=?"
        resolver
            .query(
                Calendars.CONTENT_URI,
                arrayOf(Calendars._ID),
                selection,
                arrayOf(owner, local, calendarName),
                null,
            )
            ?.use {
                if (it.moveToFirst()) return it.getLong(0)
            }
        val uri =
            Calendars.CONTENT_URI.buildUpon()
                .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
                .appendQueryParameter(Calendars.ACCOUNT_NAME, owner)
                .appendQueryParameter(Calendars.ACCOUNT_TYPE, local)
                .build()
        val values =
            ContentValues().apply {
                put(Calendars.ACCOUNT_NAME, owner)
                put(Calendars.ACCOUNT_TYPE, local)
                put(Calendars.NAME, calendarName)
                put(Calendars.OWNER_ACCOUNT, owner)
                put(Calendars.CALENDAR_DISPLAY_NAME, context.getString(R.string.app_name))
                put(Calendars.CALENDAR_COLOR, 0xff3482ff.toInt())
                put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_OWNER)
                put(Calendars.CALENDAR_TIME_ZONE, zone)
                put(Calendars.ALLOWED_REMINDERS, Reminders.METHOD_ALERT.toString())
                put(Calendars.VISIBLE, 1)
                put(Calendars.SYNC_EVENTS, 1)
            }
        return ContentUris.parseId(requireNotNull(resolver.insert(uri, values)))
    }

    fun replace(raw: String): Int {
        check(missing().isEmpty())
        val plan = JSONObject(raw)
        val list = plan.getJSONArray("events")
        val agenda = plan.optString("kind") == "agenda"
        val prefix = if (agenda) "nexio-schedule://agenda/" else "nexio-schedule://class/"
        require(list.length() <= 30000 && (agenda || list.length() > 0))
        val minutes = if (agenda) -1 else plan.optInt("alarm", -1)
        val id = calendarId()
        val token = "$prefix${UUID.randomUUID()}/"
        val ours =
            "${Events.CALENDAR_ID}=? AND ${Events.CUSTOM_APP_PACKAGE}=? AND ${Events.CUSTOM_APP_URI} LIKE ?"
        try {
            val operations = ArrayList<ContentProviderOperation>()
            for (i in 0 until list.length()) {
                val item = list.getJSONObject(i)
                val begin = item.getLong("begin")
                val end = item.getLong("end")
                require(begin < end)
                val rule = if (agenda) item.optJSONObject("rule")?.getString("rrule") else null
                val index = operations.size
                operations.add(
                    ContentProviderOperation.newInsert(Events.CONTENT_URI)
                        .withValue(Events.CALENDAR_ID, id)
                        .withValue(Events.TITLE, item.getString("title"))
                        .withValue(
                            Events.DESCRIPTION,
                            item.optString(if (agenda) "description" else "teacher"),
                        )
                        .withValue(Events.EVENT_LOCATION, item.optString("location"))
                        .withValue(Events.DTSTART, begin)
                        .apply {
                            if (rule == null) {
                                withValue(Events.DTEND, end)
                            } else {
                                withValue(Events.DURATION, "PT${(end - begin) / 1000}S")
                                withValue(Events.RRULE, rule)
                            }
                        }
                        .withValue(Events.EVENT_TIMEZONE, zone)
                        .withValue(Events.HAS_ALARM, if (minutes >= 0) 1 else 0)
                        .withValue(Events.CUSTOM_APP_PACKAGE, owner)
                        .withValue(Events.CUSTOM_APP_URI, token + item.getString("uid"))
                        .build()
                )
                if (minutes >= 0) {
                    operations.add(
                        ContentProviderOperation.newInsert(Reminders.CONTENT_URI)
                            .withValueBackReference(Reminders.EVENT_ID, index)
                            .withValue(Reminders.MINUTES, minutes)
                            .withValue(Reminders.METHOD, Reminders.METHOD_ALERT)
                            .build()
                    )
                }
                if (operations.size >= 80 || i == list.length() - 1) {
                    val results = resolver.applyBatch(CalendarContract.AUTHORITY, operations)
                    check(results.size == operations.size && results.all { it.uri != null })
                    operations.clear()
                }
            }
            resolver.delete(
                Events.CONTENT_URI,
                "$ours AND ${Events.CUSTOM_APP_URI} NOT LIKE ?",
                arrayOf(id.toString(), owner, "$prefix%", "$token%"),
            )
        } catch (error: Exception) {
            runCatching {
                resolver.delete(Events.CONTENT_URI, ours, arrayOf(id.toString(), owner, "$token%"))
            }
            throw error
        }
        return list.length()
    }
}
