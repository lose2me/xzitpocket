package live.xuda.xzitpocket.wearable

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import org.junit.Assert.*
import org.junit.Test

class WatchFrameTest {
    @Test
    fun androidMtuUsesAtMost512Bytes() {
        for ((mtu, expected) in
            listOf(-1 to 20, 23 to 20, 185 to 182, 512 to 509, 517 to 512, 600 to 512)) {
            val frame = WatchFrame(ByteArray(600), mtu)
            assertEquals(expected, frame.chunkSize)
            assertEquals(expected, frame.current().size)
        }
    }

    @Test
    fun utf8FramesAreAcknowledgedExactlyOnceAcrossBoundaries() {
        for (mtu in listOf(23, 64, 185, 517)) {
            for (size in listOf(0, 1, 16, 20, 21, 508, 509, 512, 520, 49152)) {
                val data = ByteArray(size) { (it % 256).toByte() }
                val frame = WatchFrame(data, mtu)
                val output = ByteArrayOutputStream()
                while (!frame.done) {
                    val next = frame.current()
                    assertArrayEquals(next, frame.current())
                    assertTrue(next.size in 1..frame.chunkSize)
                    output.write(next)
                    frame.acknowledge()
                }
                val bytes = ByteBuffer.wrap(output.toByteArray())
                assertEquals(data.size, bytes.int)
                assertArrayEquals(data, ByteArray(bytes.remaining()).also { bytes.get(it) })
                assertEquals((size + 3) / frame.chunkSize + 1, frame.acknowledged)
                assertThrows(IllegalStateException::class.java) { frame.acknowledge() }
            }
        }
    }

    @Test
    fun lengthCountsBytesNotCharacters() {
        val data = "高等数学 🎒".toByteArray()
        val frame = WatchFrame(data, 23)
        assertEquals(data.size, ByteBuffer.wrap(frame.current()).int)
    }
}
