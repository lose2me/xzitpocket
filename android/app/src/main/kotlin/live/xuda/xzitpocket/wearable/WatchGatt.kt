package live.xuda.xzitpocket.wearable

import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.util.UUID

internal val scheduleService: UUID = UUID.fromString("0000ab10-0000-1000-8000-00805f9b34fb")
private val scheduleData = UUID.fromString("0000ab11-0000-1000-8000-00805f9b34fb")

/**
 * All callbacks and timeouts run on the main looper. A chunk is committed only when the peripheral
 * acknowledges the previous write.
 */
@SuppressLint("MissingPermission")
internal class WatchGatt(
    private val context: Context,
    private val device: BluetoothDevice,
    private val payload: ByteArray,
    private val complete: (Map<String, Int>?, String?) -> Unit,
) : BluetoothGattCallback() {
    private enum class Phase {
        CONNECT,
        MTU,
        DISCOVER,
        WRITE,
        CLOSED,
    }

    private val handler = Handler(Looper.getMainLooper())
    private var link: BluetoothGatt? = null
    private var phase = Phase.CONNECT
    private var retry = true
    private var negotiated = 23
    private lateinit var frame: WatchFrame

    @Suppress("DEPRECATION")
    fun start() {
        phase = Phase.CONNECT
        guarded {
            link =
                device.connectGatt(
                    context,
                    false,
                    this,
                    BluetoothDevice.TRANSPORT_LE,
                    BluetoothDevice.PHY_LE_1M_MASK,
                    handler,
                )
            if (link == null) failedConnection() else waitFor(15000) { failedConnection() }
        }
    }

    private fun guarded(action: () -> Unit) {
        try {
            action()
        } catch (_: SecurityException) {
            finish("未授予蓝牙权限")
        } catch (_: RuntimeException) {
            finish("蓝牙服务暂不可用")
        }
    }

    private fun waitFor(timeout: Long, action: () -> Unit) {
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ guarded(action) }, timeout)
    }

    private fun release() {
        val gatt = link
        link = null
        handler.removeCallbacksAndMessages(null)
        runCatching { gatt?.disconnect() }
        runCatching { gatt?.close() }
    }

    private fun failedConnection() {
        // Retry once only before any bytes were sent. Replaying a partial frame
        // can corrupt a receiver which has not yet discarded its old buffer.
        if (retry && phase != Phase.WRITE && phase != Phase.CLOSED) {
            retry = false
            release()
            negotiated = 23
            waitFor(900) { start() }
        } else {
            finish("连接中断，请打开手表端课程表后重试")
        }
    }

    private fun finish(error: String?) {
        if (phase == Phase.CLOSED) return
        phase = Phase.CLOSED
        release()
        val info =
            if (error == null)
                mapOf(
                    "mtu" to negotiated,
                    "packets" to frame.acknowledged,
                    "bytes" to payload.size,
                )
            else null
        complete(info, error)
    }

    fun cancel() = finish("已取消发送")

    override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
        if (link !== gatt) return
        guarded {
            if (
                status != BluetoothGatt.GATT_SUCCESS ||
                    newState == BluetoothProfile.STATE_DISCONNECTED
            ) {
                failedConnection()
            } else if (phase == Phase.CONNECT && newState == BluetoothProfile.STATE_CONNECTED) {
                phase = Phase.MTU
                if (gatt.requestMtu(517)) waitFor(4000) { discover(gatt) } else discover(gatt)
            }
        }
    }

    override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
        if (link !== gatt || phase != Phase.MTU) return
        if (status == BluetoothGatt.GATT_SUCCESS) negotiated = mtu.coerceIn(23, 517)
        guarded { discover(gatt) }
    }

    private fun discover(gatt: BluetoothGatt) {
        phase = Phase.DISCOVER
        if (gatt.discoverServices()) waitFor(8000) { failedConnection() } else failedConnection()
    }

    override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
        if (link !== gatt || phase != Phase.DISCOVER) return
        guarded {
            val target = gatt.getService(scheduleService)?.getCharacteristic(scheduleData)
            if (
                status != BluetoothGatt.GATT_SUCCESS ||
                    target == null ||
                    target.properties and BluetoothGattCharacteristic.PROPERTY_WRITE == 0
            ) {
                finish("手表未提供可写入的 Nexio 课程表服务")
            } else {
                frame = WatchFrame(payload, negotiated)
                phase = Phase.WRITE
                write(gatt, target)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun write(gatt: BluetoothGatt, target: BluetoothGattCharacteristic) {
        val data = frame.current()
        val kind = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        val queued =
            if (Build.VERSION.SDK_INT >= 33) {
                gatt.writeCharacteristic(target, data, kind) ==
                    android.bluetooth.BluetoothStatusCodes.SUCCESS
            } else {
                target.writeType = kind
                target.value = data
                gatt.writeCharacteristic(target)
            }
        if (queued) waitFor(8000) { finish("未收到手表写入确认") }
        else finish("系统拒绝写入第 ${frame.acknowledged + 1} 个数据包")
    }

    override fun onCharacteristicWrite(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        status: Int,
    ) {
        if (link !== gatt || phase != Phase.WRITE || characteristic.uuid != scheduleData) return
        guarded {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                finish("写入第 ${frame.acknowledged + 1} 个数据包失败")
            } else {
                frame.acknowledge()
                if (frame.done) finish(null) else write(gatt, characteristic)
            }
        }
    }
}
