package live.xuda.xzitpocket

import android.content.ContentUris
import android.content.ContentValues
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Instances
import androidx.test.platform.app.InstrumentationRegistry
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Only operates in a new, randomly named local calendar. Never changes permissions or opens an
 * existing calendar, including the app calendar.
 */
class CalendarIntegrationTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val resolver = context.contentResolver
    private val name = "CalendarTest-" + UUID.randomUUID()
    private val calendar = SystemCalendar(context, name)
    private val zone = ZoneId.systemDefault()
    private val monday = LocalDate.of(2026, 12, 21)

    private fun whenAt(day: Long) =
        monday.plusDays(day).atTime(21, 30).atZone(zone).toInstant().toEpochMilli()

    private fun id(): Long? {
        return resolver
            .query(
                Calendars.CONTENT_URI,
                arrayOf(Calendars._ID),
                "${Calendars.NAME}=? AND ${Calendars.ACCOUNT_NAME}=? AND ${Calendars.ACCOUNT_TYPE}=?",
                arrayOf(name, context.packageName, CalendarContract.ACCOUNT_TYPE_LOCAL),
                null,
            )
            ?.use {
                if (it.moveToFirst()) it.getLong(0) else null
            }
    }

    private fun occurrences(id: Long): List<Pair<String, Long>> {
        val builder = Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, whenAt(0) - 3600000)
        ContentUris.appendId(builder, whenAt(40))
        return requireNotNull(
                resolver.query(
                    builder.build(),
                    arrayOf(Instances.TITLE, Instances.BEGIN),
                    "${Instances.CALENDAR_ID}=?",
                    arrayOf(id.toString()),
                    "${Instances.BEGIN} ASC",
                )
            )
            .use {
                buildList { while (it.moveToNext()) add(it.getString(0) to it.getLong(1)) }
            }
    }

    @Test
    fun replacementKeepsManualEventsAndOtherNamespaces() {
        assumeTrue("Grant calendar access on the test emulator", calendar.missing().isEmpty())
        assertNull(id())
        val begin = whenAt(0)
        val end = begin + 10800000
        val lesson =
            """{"events":[{"begin":$begin,"end":$end,"teacher":"Test","title":"课","uid":"1"}],"alarm":5}"""
        val agenda =
            """{"kind":"agenda","events":[{"begin":$begin,"end":$end,"title":"复习","uid":"2",
          "rule":{"rrule":"FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;WKST=MO;COUNT=3"}}]}"""
        try {
            assertEquals(1, calendar.replace(lesson))
            val id = requireNotNull(id())
            val manual =
                ContentValues().apply {
                    put(Events.TITLE, "手动")
                    put(Events.CALENDAR_ID, id)
                    put(Events.DTSTART, begin)
                    put(Events.DTEND, end)
                    put(Events.EVENT_TIMEZONE, zone.id)
                }
            assertNotNull(resolver.insert(Events.CONTENT_URI, manual))
            repeat(2) {
                assertEquals(1, calendar.replace(agenda))
                val list = occurrences(id)
                assertEquals(5, list.size)
                assertEquals(
                    listOf(whenAt(0), whenAt(2), whenAt(14)),
                    list.filter { it.first == "复习" }.map { it.second },
                )
            }
            assertEquals(1, calendar.replace(lesson))
            assertEquals(5, occurrences(id).size)
            // A malformed item in a later batch must roll back staged rows.
            val item = """{"begin":$begin,"end":$end,"title":"暂存","uid":"3"}"""
            val staged = (List(81) { item } + "{}").joinToString(",")
            assertTrue(
                runCatching { calendar.replace("""{"kind":"agenda","events":[$staged]}""") }
                    .isFailure
            )
            assertEquals(5, occurrences(id).size)
            assertEquals(0, calendar.replace("""{"kind":"agenda","events":[]}"""))
            assertEquals(listOf("手动", "课"), occurrences(id).map { it.first }.sorted())
        } finally {
            id()?.let {
                resolver.delete(ContentUris.withAppendedId(Calendars.CONTENT_URI, it), null, null)
            }
        }
    }
}
