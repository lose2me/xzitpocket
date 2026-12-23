package live.xuda.xzitpocket

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit
import kotlin.math.round

/** Foreground, one-shot fix for weather. Do not rely on a warm NETWORK_PROVIDER. */
internal class WeatherLocation(private val activity: Activity) {
    companion object {
        const val REQUEST = 51
        private const val permission = Manifest.permission.ACCESS_COARSE_LOCATION

        internal fun approximate(
            fix: Location,
            now: Long = SystemClock.elapsedRealtimeNanos(),
        ): List<Double>? {
            if (now - fix.elapsedRealtimeNanos !in 0L..TimeUnit.MINUTES.toNanos(15)) return null
            if (fix.latitude !in -90.0..90.0 || fix.longitude !in -180.0..180.0) return null
            return listOf(round(fix.latitude * 10) / 10, round(fix.longitude * 10) / 10)
        }
    }

    private var reply: MethodChannel.Result? = null
    private val handler = Handler(Looper.getMainLooper())
    private val signals = mutableListOf<CancellationSignal>()
    private val timeout = Runnable { finish() }

    fun request(result: MethodChannel.Result) {
        if (reply != null) {
            result.error("BUSY", null, null)
            return
        }
        reply = result
        if (granted()) locate()
        else
            try {
                activity.requestPermissions(arrayOf(permission), REQUEST)
            } catch (_: RuntimeException) {
                finish(error = "DENIED")
            }
    }

    private fun granted() =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    @SuppressLint("MissingPermission")
    fun locate() {
        val pending = reply ?: return
        if (!granted()) return finish(error = "DENIED")
        try {
            val manager = activity.getSystemService(LocationManager::class.java) ?: return finish()
            if (!LocationManagerCompat.isLocationEnabled(manager)) return finish(error = "DISABLED")
            val providers = buildList {
                if (Build.VERSION.SDK_INT >= 31) add(LocationManager.FUSED_PROVIDER)
                add(LocationManager.NETWORK_PROVIDER)
                add(LocationManager.GPS_PROVIDER)
            }
                .filter { manager.isProviderEnabled(it) }
            val cached =
                (providers + LocationManager.PASSIVE_PROVIDER)
                    .mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }
                    .sortedByDescending { it.elapsedRealtimeNanos }
                    .firstNotNullOfOrNull { approximate(it) }
            if (cached != null) return finish(cached)
            var waiting = providers.size
            val executor = ContextCompat.getMainExecutor(activity)
            handler.postDelayed(timeout, 12000)
            for (provider in providers) {
                if (reply !== pending) return
                val signal = CancellationSignal()
                signals.add(signal)
                try {
                    LocationManagerCompat.getCurrentLocation(manager, provider, signal, executor) {
                        location ->
                        if (reply === pending) {
                            waiting--
                            val pair = location?.let { approximate(it) }
                            if (pair != null || waiting == 0) finish(pair)
                        }
                    }
                } catch (_: RuntimeException) {
                    waiting--
                }
            }
            if (waiting == 0) finish()
        } catch (_: RuntimeException) {
            finish()
        }
    }

    fun cancel() = finish()

    private fun finish(coordinates: List<Double>? = null, error: String = "UNAVAILABLE") {
        val result = reply ?: return
        reply = null
        handler.removeCallbacks(timeout)
        signals.forEach { it.cancel() }
        signals.clear()
        if (coordinates != null) result.success(coordinates) else result.error(error, null, null)
    }
}
