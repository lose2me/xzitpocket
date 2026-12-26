package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class SuperIslandTest {
    private fun payload(
        before: Boolean,
        right: Int = 2,
        room: String = "A101",
        aod: Int = 1,
        glow: Boolean = false,
    ) =
        islandParams(
            course = "物理",
            room = room,
            description = "08:00 A101",
            before = before,
            now = 5000L,
            end = 65001L,
            sequence = 10L,
            left = 0,
            right = right,
            aod = aod,
            glow = glow,
            link = "intent:#Intent;end",
            label = { if (it == "minutes") "%d分钟" else it },
        )

    private fun Map<*, *>.nested(key: String) = get(key) as Map<*, *>

    @Test
    fun countdownBelongsToSystemUiAndKeepsTheSameDeadline() {
        val data = payload(before = true, aod = 2, glow = true)
        assertEquals("outer_glow", data["outEffectSrc"])
        assertEquals("2分钟", data["aodTitle"])
        assertEquals(true, data["enableFloat"])
        val big = data.nested("param_island").nested("bigIslandArea")
        assertEquals("物理", big.nested("imageTextInfoLeft").nested("textInfo")["title"])
        val digit = big.nested("sameWidthDigitInfo")
        assertEquals("starts", digit["content"])
        val timer = digit.nested("timerInfo")
        assertEquals(65001L, timer["timerWhen"])
        assertEquals(5000L, timer["timerSystemCurrent"])
        assertEquals(data.nested("hintInfo")["timerInfo"], timer)
    }

    @Test
    fun noEmptyLocationOrExtraTimerWithStaticSlots() {
        val data = payload(before = true, right = 1, room = "")
        assertEquals("物理", data["aodTitle"])
        val big = data.nested("param_island").nested("bigIslandArea")
        assertFalse(big.containsKey("sameWidthDigitInfo"))
        assertEquals("物理", big.nested("textInfo")["title"])
    }

    @Test
    fun inClassSwitchesToEndTimeWithoutAnotherFloatingWindow() {
        val data = payload(before = false, right = 1)
        assertEquals("", data["outEffectSrc"])
        assertEquals("A101", data["aodTitle"])
        assertEquals(false, data["enableFloat"])
        val big = data.nested("param_island").nested("bigIslandArea")
        assertEquals("inClass", big.nested("imageTextInfoLeft").nested("textInfo")["title"])
        assertEquals("ends", big.nested("sameWidthDigitInfo")["content"])
    }
}
