package live.xuda.xzitpocket

/** Recompute the remaining time when Android batches an inexact alarm. */
internal fun leadTimeTitle(
    start: Long,
    now: Long,
    template: String,
    started: String,
    fallback: String,
): String? {
    if (start <= 0L || template.isBlank() || started.isBlank()) return fallback
    if (now >= start + 60_000L) return null
    if (now >= start) return started
    val minutes = (start - now + 59_999L) / 60_000L
    return template.replaceFirst("%d", minutes.toString())
}

internal enum class NoticePhase { UPCOMING, STARTED, IN_CLASS }

internal data class NoticeWindow(val phase: NoticePhase, val until: Long)

/** A late alarm must not flash "class started" after the 15-second window. */
internal fun courseWindow(
    kind: String,
    at: Long,
    begins: Long,
    end: Long,
    now: Long,
    activity: Boolean,
    inClass: Boolean,
): NoticeWindow? {
    if (at > now || now >= end) return null
    if (kind == "live") return NoticeWindow(NoticePhase.IN_CLASS, end)
    if (kind != "next" || !activity || begins <= at) return null
    if (now < begins) return NoticeWindow(NoticePhase.UPCOMING, begins)
    if (!inClass && now < begins + 15_000) {
        return NoticeWindow(NoticePhase.STARTED, minOf(end, begins + 15_000))
    }
    return null
}
