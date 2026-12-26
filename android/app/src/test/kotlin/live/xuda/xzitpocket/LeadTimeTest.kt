package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LeadTimeTest {
    @Test
    fun noDuplicateOrStaleLeadAtTheClassBoundary() {
        fun phase(
            now: Long,
            kind: String = "next",
            at: Long = 10,
            live: Boolean = true,
            reminder: Boolean = true,
        ) = courseWindow(kind, at, 30, 180030, now, live, reminder)
        val early = NoticeWindow(NoticePhase.UPCOMING, 30)
        assertEquals(early, phase(10))
        assertEquals(early, phase(29))
        assertNull(phase(30))
        assertNull(phase(30, at = 30))
        assertNull(phase(10, kind = "summary"))
        assertNull(phase(9))
        assertNull(phase(10, live = false))
        val started = NoticeWindow(NoticePhase.STARTED, 15030)
        assertEquals(started, phase(30, reminder = false))
        assertEquals(started, phase(15029, reminder = false))
        assertNull(phase(15030, reminder = false))
        assertEquals(NoticeWindow(NoticePhase.IN_CLASS, 180030), phase(100, kind = "live"))
        assertNull(phase(180030, kind = "live"))
    }

    @Test
    fun progressUsesTheRealClassStartAndRoundsRemainingMinutesUp() {
        assertEquals(2L, remainingMinutes(70000, 0))
        assertEquals(1L, remainingMinutes(70000, 10000))
        assertEquals(0L, remainingMinutes(70000, 70001))
        assertEquals(0, courseProgress(10, 90, 0))
        assertEquals(50, courseProgress(10, 90, 50))
        assertEquals(100, courseProgress(10, 90, 90))
    }

    private fun caption(elapsed: Long) =
        leadTimeTitle(
            1_200_000L,
            elapsed,
            "%d 分钟后上课 数学",
            "开始上课 数学",
            "old",
        )

    @Test
    fun usesTheRealDeliveryTime() {
        assertEquals("20 分钟后上课 数学", caption(1))
        assertEquals("16 分钟后上课 数学", caption(275_275))
        assertEquals("1 分钟后上课 数学", caption(1_199_999))
    }

    @Test
    fun avoidsStaleAlertsAndHandlesOlderPlans() {
        assertEquals("开始上课 数学", caption(1_200_000))
        assertNull(caption(1_260_000))
        assertEquals("old", leadTimeTitle(0, 50, "", "", "old"))
    }
}
