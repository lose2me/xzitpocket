package live.xuda.xzitpocket.wearable

import io.flutter.plugin.common.MethodChannel

internal interface WearableLink {
    fun discover(reply: MethodChannel.Result)
    fun send(id: String, payload: ByteArray, reply: MethodChannel.Result)
    fun cancel()
}
