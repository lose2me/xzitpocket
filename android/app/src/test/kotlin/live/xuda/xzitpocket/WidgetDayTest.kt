package live.xuda.xzitpocket

import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetDayTest {
    private val zone = ZoneId.of("America/New_York")
    private val spring = LocalDate.of(2026, 3, 8)

    private fun at(day: LocalDate, hour: Int) =
        day.atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()

    @Test
    fun onlySingleDayViewsSwitchAfterSummary() {
        val cutoff = at(spring, 20)
        val times = longArrayOf(at(spring.minusDays(1), 18), cutoff, at(spring.plusDays(1), 21))
        val before = WidgetDay(cutoff - 1, times, zone)
        assertFalse(before.tomorrow)
        assertEquals(cutoff, before.next)
        val after = WidgetDay(cutoff, times, zone)
        assertTrue(after.tomorrow)
        assertEquals(1, after.offset(0, 0))
        assertEquals(1, after.offset(3, 0))
        assertEquals(0, after.offset(1, 0))
        assertEquals(0, after.offset(2, 0))
        assertEquals(1, after.offset(2, 1))
        assertEquals(at(spring.plusDays(1), 0), after.next)
        assertFalse(WidgetDay(after.next, times, zone).tomorrow)
    }

    @Test
    fun transitionsResetAtLocalMidnightEvenWithoutUpcomingCourses() {
        val start = at(spring, 0)
        val day = WidgetDay(start, longArrayOf(), zone)
        assertFalse(day.tomorrow)
        assertEquals(23 * 3600000L, day.next - start)
        val fall = at(LocalDate.of(2026, 11, 1), 0)
        assertEquals(25 * 3600000L, WidgetDay(fall, longArrayOf(), zone).next - fall)
    }
}
