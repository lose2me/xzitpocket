package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LeadTimeTest {
    @Test
    fun noDuplicateOrStaleLeadAtTheClassBoundary() {
        assertEquals(true, preClassActive(true, "next", 10, 30, 10))
        assertEquals(true, preClassActive(true, "next", 10, 30, 29))
        assertEquals(false, preClassActive(true, "next", 10, 30, 30))
        assertEquals(false, preClassActive(true, "next", 30, 30, 30))
        assertEquals(false, preClassActive(true, "summary", 10, 30, 10))
        assertEquals(false, preClassActive(true, "next", 10, 30, 9))
        assertEquals(false, preClassActive(false, "next", 10, 30, 10))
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
