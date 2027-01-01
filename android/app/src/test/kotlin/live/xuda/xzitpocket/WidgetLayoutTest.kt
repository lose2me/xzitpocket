package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetLayoutTest {
    @Test
    fun theSquareFaceKeepsItsSummaryAsLongAsAllFiveLinesFit() {
        val standard = WidgetLayout(160, 160, 3, 1f, 1f)
        val smaller = WidgetLayout(154, 132, 3, 1f, 1f)
        assertTrue(standard.overview)
        assertEquals(14f, standard.overviewDetail, .01f)
        val short = WidgetLayout(110, 106, 3, 1f, 1f)
        assertTrue(short.overview)
        assertEquals(12f, short.overviewDetail, .01f)
        assertTrue(smaller.overview)
        assertTrue(smaller.overviewGap < standard.overviewGap)
        assertFalse(WidgetLayout(310, 72, 3, 1f, 1f).overview)
        assertFalse(WidgetLayout(152, 136, 3, 1f, 1.5f).summary)
        assertFalse(WidgetLayout(160, 160, 1, 1f, 1f).overview)
    }

    @Test
    fun overviewFitsTheTitleAndTimeBeforeAddingItsFooter() {
        for (size in listOf(110 to 106, 160 to 160)) {
            for (font in listOf(1f, 1.35f, 1.8f)) {
                val layout = WidgetLayout(size.first, size.second, 3, 1f, font)
                val available = size.first - 2 * layout.horizontal - 8
                assertTrue(layout.overview)
                assertTrue(layout.overviewTitle * 4 <= available)
                assertTrue(layout.overviewDetail * 6 <= available - 18)
            }
        }
    }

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
        assertFalse(large.fullRange(false))
        assertTrue(large.fullRange(true))
        assertEquals(18f, WidgetLayout(160, 160, 1, 1f, 1.8f).stackedTimeSize, .01f)
        assertEquals(12f, WidgetLayout(160, 160, 1, 1f, 1f).stackedTimeSize, .01f)
    }

    @Test
    fun sparseDaysAllowAddressAndTeacherOnSeparateLines() {
        val paired = WidgetLayout(275, 294, 2, 1f, 1f)
        assertEquals(3, paired.lines(2))
        assertEquals(2, paired.titleLines(2))
        assertEquals(1, paired.lines(paired.rows))
    }

    @Test
    fun timeAndLocationFitOnSeparateLinesInBothSquareAndPairedCards() {
        for (layout in listOf(WidgetLayout(160, 160, 1, 1f, 1f), WidgetLayout(344, 160, 2, 1f, 1f))) {
            assertEquals(2, layout.rows)
            assertEquals(2, layout.lines())
        }
        val pad = WidgetLayout(110, 106, 3, 1f, 1f)
        assertTrue(pad.overview)
        assertFalse(pad.summary)
        val short = WidgetLayout(344, 92, 0, 1f, 1f)
        assertEquals(1, short.rows)
        assertEquals(1, short.lines())
    }

    @Test
    fun allSupportedSizesReserveSpaceForEveryDisplayedLine() {
        for (h in 40..480 step 4) for (kind in 0..3) {
            for (font in listOf(.8f, 1f, 1.3f, 1.8f, 2f)) {
                val metrics = WidgetLayout(240, h, kind, 1f, font)
                val head = if (metrics.hasHeader) metrics.heading * 1.5 + metrics.headerGap else 0.0
                for (count in 1..metrics.rows) {
                    val lines = metrics.lines(count)
                    val title = metrics.title * 1.5 * metrics.titleLines(count)
                    val detail = metrics.detail * 1.5
                    val info = if (metrics.mini && lines > 1)
                        kotlin.math.round(metrics.detail * 1.18) + detail * (lines - 1)
                    else detail * lines
                    val row = metrics.spacing + title + info
                    val required = metrics.vertical + metrics.bottomInset + head + row * count
                    assertTrue("kind=$kind h=$h font=$font rows=$count need=$required", required <= h + .01)
                }
            }
        }
    }
}
