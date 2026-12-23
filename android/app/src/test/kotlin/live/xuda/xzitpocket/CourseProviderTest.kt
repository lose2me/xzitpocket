package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Test

class CourseProviderTest {
    @Test
    fun onlyCurrentIntervalsHavePositiveRemainingMinutes() {
        val start = 1_797_897_600_000L
        val end = start + 90 * 60_000L
        assertEquals(0L, minutesLeft(0, 0, start))
        assertEquals(0L, minutesLeft(-1, end, start))
        assertEquals(0L, minutesLeft(start, end, start - 1))
        assertEquals(90L, minutesLeft(start, end, start))
        assertEquals(30L, minutesLeft(start, end, start + 3_600_001L))
        assertEquals(1L, minutesLeft(start, end, end - 1))
        assertEquals(0L, minutesLeft(start, end, end))
    }
}
