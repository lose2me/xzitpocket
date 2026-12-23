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

/** An upcoming live activity expires at the start of class, never at dismissal. */
internal fun preClassActive(
    promote: Boolean,
    kind: String,
    at: Long,
    begins: Long,
    now: Long,
): Boolean = promote && kind == "next" && at <= now && now < begins
