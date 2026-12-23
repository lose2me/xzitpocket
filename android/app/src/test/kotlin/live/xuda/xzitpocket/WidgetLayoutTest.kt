package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetLayoutTest {
    @Test
    fun launcherSpacingKeepsTheSelectedGridAndNeverConsumesTheLastRow() {
        for ((mode, insets) in listOf(0 to 0, 12 to 14, 8 to 10, 21 to 5, 17 to 2).withIndex()) {
            val normal = WidgetLayout(300, 160, 0, 1f, 1f, mode)
            assertEquals(insets, normal.top to normal.bottom)
            val small = WidgetLayout(120, 42, 3, 1.5f, 2f, mode)
            assertTrue(42 - small.top - small.bottom >= 40)
            assertEquals(1, small.rows)
        }
    }

    @Test
    fun compactAndShortCellsKeepTheTitle() {
        val original = WidgetLayout(260, 40, 3, 1.35f, 1.5f)
        assertFalse(original.hasHeader)
        assertEquals(1, original.rows)
        assertEquals(0, original.lines())
        assertTrue(original.title * 1.3 + 10 <= 40 - 2 * original.vertical + .01)
        val narrow = WidgetLayout(110, 110, 1, 1f, 1f)
        assertTrue(narrow.mini && narrow.hasHeader)
        assertTrue(narrow.lines() >= 1)
    }

    @Test
    fun twoDaysAdaptPerColumnAndLargerTextReducesDensity() {
        val portrait = WidgetLayout(240, 185, 2, 1f, 1f)
        assertTrue(portrait.mini)
        assertEquals(3, portrait.rows)
        val landscape = WidgetLayout(520, 120, 2, 1f, 1f)
        assertFalse(landscape.mini)
        assertTrue(landscape.rows < portrait.rows)
        val large = WidgetLayout(240, 185, 2, 1.35f, 1.3f)
        assertTrue(large.rows < portrait.rows)
        assertTrue(large.title > portrait.title)
        assertFalse(large.fullRange)
    }

    @Test
    fun sparseDaysAllowAddressAndTeacherOnSeparateLines() {
        val paired = WidgetLayout(275, 294, 2, 1f, 1f)
        assertEquals(3, paired.lines(2))
        assertEquals(2, paired.titleLines(2))
        assertEquals(1, paired.lines(paired.rows))
    }

    @Test
    fun allSupportedSizesReserveSpaceForEveryDisplayedLine() {
        for (h in 40..480 step 4) for (kind in 0..3) {
            for (font in listOf(.8f, 1f, 1.3f, 1.8f, 2f)) {
                val metrics = WidgetLayout(240, h, kind, 1f, font)
                val row = 10 + metrics.title * 1.3 + metrics.detail * 1.3 * metrics.lines()
                val head = if (metrics.hasHeader) metrics.heading * 1.3 + 4 else 0.0
                assertTrue(head + row * metrics.rows + 2 * metrics.vertical <= h + .01)
            }
        }
    }
}
