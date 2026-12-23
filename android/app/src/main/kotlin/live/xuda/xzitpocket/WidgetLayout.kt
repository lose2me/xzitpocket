package live.xuda.xzitpocket

import kotlin.math.ceil
import kotlin.math.min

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
    val columnWidth = if (pair) (width - 6) / 2 else width
    val horizontal = if (columnWidth < 140) 6 else 10
    val vertical =
        when {
            bodyHeight < 60 -> 3
            bodyHeight < 100 -> 6
            else -> 10
        }
    private val available = (bodyHeight - 2 * vertical).coerceAtLeast(1)
    private val titleSize = if (kind == 3) 17f else 15f
    // Scale the text as requested unless the shortest launcher slot cannot fit one line.
    val scale =
        min(
            (preferred.coerceIn(.8f, 1.5f) * system).coerceIn(.75f, 1.8f),
            ((available - 10) / (1.3f * titleSize)).coerceAtLeast(.75f),
        )
    val title = titleSize * scale
    val detail = 12 * scale
    val heading = min(14 * scale, if (columnWidth < 145) 14f else 18f)
    val mini = columnWidth < 185 * scale.coerceIn(1f, 1.4f) || kind == 1
    private val headerHeight = ceil(heading * 1.3).toInt() + 4
    private val titleHeight = ceil(title * 1.3).toInt() + 10
    private val line = ceil(detail * 1.3).toInt()
    private val rowHeight = titleHeight + line
    val hasHeader = available >= headerHeight + rowHeight + 6
    private val body = available - if (hasHeader) headerHeight else 0
    val rows = if (kind == 3) 1 else (body / rowHeight).coerceIn(1, 10)

    fun lines(count: Int = rows): Int =
        ((body / count.coerceIn(1, rows) - titleHeight) / line).coerceIn(0, if (mini) 3 else 2)

    fun titleLines(count: Int): Int =
        if (body / count.coerceIn(1, rows) >= titleHeight + lines(count) * line + titleHeight - 10)
            2
        else 1

    // Leave room for time range, course name and a full h:mm:ss at larger font scales.
    val timerFits = !mini && columnWidth >= 256 * scale
    val fullRange = !mini || columnWidth - 2 * horizontal - 22 >= 73 * scale
}
