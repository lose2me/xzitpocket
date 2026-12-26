package live.xuda.xzitpocket.wearable

import org.json.JSONObject

/** Nexio's XMS receiver indexes chunks from zero and counts UTF-16 code units
 * in "total". The transport limit, in contrast, is measured in UTF-8 bytes. */
internal object BandFrames {
    const val SINGLE_LIMIT = 16 * 1024
    const val PART_LIMIT = 3 * 1024

    fun encode(data: ByteArray): List<ByteArray> {
        if (data.size <= SINGLE_LIMIT) return listOf(data)
        val id = "c" + System.currentTimeMillis().toString(36)
        val parts = mutableListOf<String>()
        var start = 0
        while (start < data.size) {
            var end = minOf(start + PART_LIMIT, data.size)
            // Keep a partial code point with the next frame.
            while (end < data.size && data[end].toInt() and 0xc0 == 0x80) end--
            parts.add(data.decodeToString(start, end))
            start = end
        }
        val chars = parts.sumOf { it.length }
        return parts.mapIndexed { index, text ->
            val chunk = JSONObject()
                .put("id", id).put("i", index)
                .put("n", parts.size).put("total", chars)
            JSONObject()
                .put("protocol", "nexio.schedule")
                .put("action", "chunk")
                .put("chunk", chunk)
                .put("text", text)
                .toString().encodeToByteArray()
        }
    }
}
