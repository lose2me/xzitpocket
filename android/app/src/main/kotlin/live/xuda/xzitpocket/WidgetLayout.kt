package live.xuda.xzitpocket

import kotlin.math.ceil
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * All dimensions are dp. Reserve padding and actual line heights before admitting another course.
 */
internal class WidgetLayout(
    width: Int,
    height: Int,
    kind: Int,
    preferred: Float,
    system: Float,
    padding: Int = 0,
) {
    private val margins =
        when (padding) {
            1 -> 12 to 14
            2 -> 8 to 10
            3 -> 21 to 5
            4 -> 17 to 2
            else -> 0 to 0
        }
    private val availableMargin = (height - 40).coerceAtLeast(0)
    val top = margins.first.coerceAtMost(availableMargin)
    val bottom = margins.second.coerceAtMost(availableMargin - top)
    private val bodyHeight = height - top - bottom
    val pair = kind == 2
    private val square = kind == 3
    private val columnWidth = if (pair) (width - 8) / 2 else width
    val horizontal = when {
        columnWidth < 140 -> 6
        square -> 10
        kind == 0 -> 11
        else -> 9
    }
    val vertical = when {
        bodyHeight < 60 -> 3
        bodyHeight < 120 -> 5
        square -> 12
        else -> 9
    }
    val bottomInset = if (bodyHeight < 120 || square) vertical else if (pair || kind == 1) 6 else 8
    private val available = (bodyHeight - vertical - bottomInset).coerceAtLeast(1)
    private val titleSize = if (square) 17f else 14f
    // Clamp only if the shortest launcher slot cannot hold a single title.
    val scale = min(
        (preferred.coerceIn(.8f, 1.5f) * system).coerceIn(.75f, 1.8f),
        ((available - 8) / (1.5f * titleSize)).coerceAtLeast(.75f),
    )
    val title = titleSize * scale
    val detail = 12 * scale
    val heading = min(14 * scale, if (columnWidth < 145) 14f else 18f)
    val mini = columnWidth < 185 * scale.coerceIn(1f, 1.4f) || kind == 1
    val headerGap = if (mini) 3 else 4
    val spacing = if (mini) 7 else 8
    private val headerHeight = ceil(heading * 1.5).toInt() + headerGap
    private val titleHeight = ceil(title * 1.5).toInt()
    private val line = ceil(detail * 1.5).toInt()
    private val rowHeight = titleHeight + line + spacing
    val hasHeader = available >= headerHeight + rowHeight
    private val body = available - if (hasHeader) headerHeight else 0
    val rows = if (square) 1 else (body / rowHeight).coerceIn(1, 10)

    // Single-line numeric ranges use a shorter font ascent than CJK room names.
    private val rangeHeight = (detail * 1.18f).roundToInt()
    private fun textHeight(count: Int) = body / count.coerceIn(1, rows) - spacing

    fun lines(count: Int = rows): Int {
        val h = textHeight(count) - titleHeight
        return when {
            h < line -> 0
            !mini -> min(h / line, 2)
            h >= rangeHeight + 2 * line -> 3
            h >= rangeHeight + line -> 2
            else -> 1
        }
    }

    fun titleLines(count: Int): Int {
        val lines = lines(count)
        val details = if (mini && lines > 1) rangeHeight + (lines - 1) * line else lines * line
        return if (textHeight(count) >= titleHeight * 2 + details) 2 else 1
    }

    // Reserve the icon and gap before sizing the numeric time range. A short
    // square keeps a four-character title and the room ahead of its footer.
    private val contentWidth = columnWidth - 2 * horizontal - 8
    private val rangeWidth = contentWidth - 18
    val overviewTitle = min(title, contentWidth / 4f)
    val overviewDetail = min(14 * scale, rangeWidth / 6f)
    private val mainHeight = ceil(overviewTitle * 1.5 + overviewDetail * 2.7).toInt()
    val overview = square && overviewDetail >= 10 && body >= mainHeight
    val summary = overview && body >= mainHeight + line && contentWidth >= 72 * scale
    val overviewGap = ((body - mainHeight - if (summary) line else 0) /
        (if (summary) 32f else 14f)).coerceIn(0f, scale)
    val timerFits = !mini && columnWidth >= 256 * scale
    // The compact row spends 8 + 12 dp on padding, 4 on the strip and 10 on its gap.
    private val rangeLimit = (columnWidth - 2 * horizontal - 34) / 6f
    val stackedTimeSize = if (rangeLimit >= 10) min(detail, rangeLimit) else detail
    fun fullRange(stacked: Boolean) = rangeLimit >= if (stacked) min(detail, 10f) else detail
}
