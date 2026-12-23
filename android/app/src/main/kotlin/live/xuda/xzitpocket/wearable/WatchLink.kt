package live.xuda.xzitpocket.wearable

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

/** The Flutter side receives temporary handles, never a device address list. */
@SuppressLint("MissingPermission")
internal class WatchLink(private val activity: Activity) : WearableLink {
    companion object {
        const val REQUEST = 57
    }

    private val main = Handler(Looper.getMainLooper())
    private val found = linkedMapOf<String, BluetoothDevice>()
    private val labels = mutableMapOf<String, String>()
    private var waiting: MethodChannel.Result? = null
    private var scanner: BluetoothLeScanner? = null
    private var callback: ScanCallback? = null
    private var transfer: WatchGatt? = null

    private val required
        get() =
            if (Build.VERSION.SDK_INT >= 31) {
                arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
            } else emptyArray()

    private fun missing() = required.filter {
        activity.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
    }

    override fun discover(reply: MethodChannel.Result) {
        if (waiting != null || transfer != null) return reply.error("BUSY", "蓝牙正在使用", null)
        waiting = reply
        found.clear()
        labels.clear()
        val requested = missing()
        if (requested.isNotEmpty()) {
            try {
                activity.requestPermissions(requested.toTypedArray(), REQUEST)
            } catch (_: RuntimeException) {
                end("无法申请蓝牙权限")
            }
        } else onPermissionResult()
    }

    fun onPermissionResult() {
        if (waiting == null) return
        if (missing().isNotEmpty()) return end("请允许访问附近设备以发送课表")
        try {
            val adapter = activity.getSystemService(BluetoothManager::class.java)?.adapter
            if (adapter == null || !adapter.isEnabled) return end("请先打开蓝牙并确认设备支持低功耗蓝牙")
            if (Build.VERSION.SDK_INT < 31) {
                // Old platforms require location for BLE scans. Only show paired devices there.
                adapter.bondedDevices
                    .filter { it.type != BluetoothDevice.DEVICE_TYPE_CLASSIC }
                    .forEach {
                        remember(it, it.name)
                    }
                return end()
            }
            val ble = adapter.bluetoothLeScanner ?: return end("设备不支持低功耗蓝牙")
            scanner = ble
            val listener =
                object : ScanCallback() {
                    override fun onScanResult(callbackType: Int, result: ScanResult) {
                        if (this !== callback) return
                        remember(result.device, result.scanRecord?.deviceName)
                    }

                    override fun onScanFailed(errorCode: Int) {
                        if (this === callback) end("无法查找手表，请稍后再试")
                    }
                }
            callback = listener
            val filter = ScanFilter.Builder().setServiceUuid(ParcelUuid(scheduleService)).build()
            ble.startScan(listOf(filter), ScanSettings.Builder().build(), listener)
            main.postDelayed({ end() }, 8000)
        } catch (_: RuntimeException) {
            end("请检查蓝牙状态和附近设备权限")
        }
    }

    private fun remember(device: BluetoothDevice, name: String?) {
        if (found.size >= 64 || device in found.values) return
        val id = UUID.randomUUID().toString()
        found[id] = device
        labels[id] = name?.takeIf { it.isNotBlank() } ?: "Nexio ${found.size}"
    }

    private fun end(error: String? = null) {
        main.removeCallbacksAndMessages(null)
        callback?.let { listener -> runCatching { scanner?.stopScan(listener) } }
        callback = null
        scanner = null
        val result = waiting
        waiting = null
        if (error == null) {
            result?.success(found.keys.map { mapOf("id" to it, "name" to labels[it]) })
        } else result?.error("WATCH", error, null)
    }

    override fun send(id: String, payload: ByteArray, reply: MethodChannel.Result) {
        if (waiting != null || transfer != null) return reply.error("BUSY", "蓝牙正在使用", null)
        val selected = found[id] ?: return reply.error("WATCH", "请重新查找手表", null)
        if (missing().isNotEmpty()) return reply.error("WATCH", "未授予蓝牙权限", null)
        val sender =
            WatchGatt(activity.applicationContext, selected, payload) { info, error ->
                transfer = null
                if (error != null) reply.error("WATCH", error, null) else reply.success(info)
            }
        transfer = sender
        sender.start()
    }

    override fun cancel() {
        end("已取消查找")
        found.clear()
        labels.clear()
        transfer?.cancel()
    }
}
