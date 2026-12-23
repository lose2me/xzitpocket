package live.xuda.xzitpocket.wearable

import java.nio.ByteBuffer

/** The four byte, big-endian header carries the UTF-8 length, excluding itself. */
internal class WatchFrame(payload: ByteArray, mtu: Int) {
    private val data =
        ByteBuffer.allocate(payload.size + 4).putInt(payload.size).put(payload).array()
    // Even when Android negotiates MTU 517, GATT_MAX_ATTR_LEN is 512 (#130).
    val chunkSize = mtu.coerceIn(23, 517).minus(3).coerceAtMost(512)
    var acknowledged = 0
        private set

    private var cursor = 0
    val done
        get() = cursor == data.size

    fun current(): ByteArray {
        check(!done)
        return data.copyOfRange(cursor, minOf(cursor + chunkSize, data.size))
    }

    fun acknowledge() {
        check(!done)
        cursor = minOf(cursor + chunkSize, data.size)
        acknowledged++
    }
}
