package live.xuda.xzitpocket

import live.xuda.xzitpocket.wearable.BandFrames
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class BandFramesTest {
    @Test
    fun keepsSmallPacketsIntactAndReconstructsUtf8AtEveryBoundary() {
        val small = ByteArray(16 * 1024)
        assertSame(small, BandFrames.encode(small).single())
        for (offset in 1..3) {
            val original = "a".repeat(3072 - offset) + "🎒选修\n中文\"\\".repeat(4000)
            val frames = BandFrames.encode(original.encodeToByteArray())
            val rebuilt = StringBuilder()
            val ids = mutableSetOf<String>()
            assertTrue(frames.size > 10)
            frames.forEachIndexed { index, frame ->
                val json = JSONObject(frame.decodeToString())
                assertEquals("nexio.schedule", json.getString("protocol"))
                assertEquals("chunk", json.getString("action"))
                val chunk = json.getJSONObject("chunk")
                ids += chunk.getString("id")
                assertEquals(index, chunk.getInt("i"))
                assertEquals(frames.size, chunk.getInt("n"))
                assertEquals(original.length, chunk.getInt("total"))
                val body = json.getString("text")
                assertTrue(body.encodeToByteArray().size <= 3072)
                rebuilt.append(body)
            }
            assertEquals(1, ids.size)
            assertEquals(original, rebuilt.toString())
        }
    }
}
