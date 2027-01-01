package live.xuda.xzitpocket

import java.text.Collator
import java.util.Locale

internal fun chineseRanks(words: List<String>): List<Int> {
    val collator = Collator.getInstance(Locale.CHINA).apply { strength = Collator.SECONDARY }
    val keys = words.map(collator::getCollationKey)
    val indices = keys.indices.sortedBy { keys[it] }
    val ranks = MutableList(words.size) { 0 }
    for (i in 1 until indices.size) {
        val previous = indices[i - 1]
        val current = indices[i]
        ranks[current] = if (keys[current].compareTo(keys[previous]) == 0) ranks[previous] else i
    }
    return ranks
}
