@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.haooz.nexio.ohos

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.haooz.chedule.data.platform.PrivacyConsent
import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.ui.activities.today.WeatherData
import com.haooz.chedule.ui.activities.today.toCardData
import com.haooz.chedule.ui.utils.rememberWeatherVisible
import com.haooz.chedule.weather.WeatherPlace
import com.haooz.chedule.weather.WeatherRepository
import com.haooz.chedule.weather.WeatherStore
import kotlinx.cinterop.CFunction
import kotlinx.cinterop.COpaquePointer
import kotlinx.cinterop.CPointer
import kotlinx.cinterop.invoke
import kotlinx.cinterop.reinterpret
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

private data class LocationResult(val granted: Boolean, val place: WeatherPlace?)

// Compose 主线程发起请求并消费 ArkTS 回调。编号可丢弃取消或超时后的结果。
private object WeatherLocationBridge {
    val foreground = MutableStateFlow(false)
    var host: CPointer<CFunction<(Int, Boolean) -> Boolean>>? = null
    private var nextId = 0
    private var pending: Pair<Int, CompletableDeferred<LocationResult>>? = null

    suspend fun locate(prompt: Boolean): LocationResult? {
        val request = host ?: return null
        val id = ++nextId
        val result = CompletableDeferred<LocationResult>()
        pending = id to result
        return try {
            if (request.invoke(id, prompt)) {
                withTimeoutOrNull(if (prompt) 120_000L else 15_000L) { result.await() }
            } else {
                null
            }
        } finally {
            if (pending?.first == id) pending = null
        }
    }

    fun finish(id: Int, result: LocationResult) {
        val (requestId, response) = pending ?: return
        if (id == requestId) response.complete(result)
    }
}

@CName("XzitOnWeatherLocationHostReady")
fun onWeatherLocationHostReady(fn: COpaquePointer?) {
    WeatherLocationBridge.host = fn?.reinterpret<CFunction<(Int, Boolean) -> Boolean>>()
}

@CName("XzitOnWeatherLocationResult")
fun onWeatherLocationResult(id: Int, granted: Boolean, hasFix: Boolean, latitude: Double, longitude: Double) {
    val place = if (granted && hasFix && latitude in -90.0..90.0 && longitude in -180.0..180.0) {
        WeatherPlace(latitude = latitude, longitude = longitude)
    } else {
        null
    }
    WeatherLocationBridge.finish(id, LocationResult(granted, place))
}

@CName("XzitSetWeatherForeground")
fun setWeatherForeground(foreground: Boolean) {
    WeatherLocationBridge.foreground.value = foreground
}

@Composable
internal fun rememberOhosWeather(): Triple<WeatherData, Boolean, () -> Unit> {
    val prefs = remember { AppStorage.store("weather_prefs") }
    val privacyConsented by PrivacyConsent.consented.collectAsState()
    val visible = rememberWeatherVisible()
    val foreground by WeatherLocationBridge.foreground.collectAsState()
    val snapshot by WeatherStore.snapshot.collectAsState()
    val refreshToken by WeatherStore.refreshToken.collectAsState()
    val requests = remember(privacyConsented, visible) { Channel<Unit>(Channel.CONFLATED) }
    var hasPermission by remember { mutableStateOf(false) }
    val needsLocation = remember { WeatherData(needsLocation = true, loaded = true) }
    var fallback by remember { mutableStateOf(needsLocation) }

    // 今日页和课表顶栏共用快照。自动刷新只查询已有权限，授权框只由卡片点击触发。
    LaunchedEffect(privacyConsented, visible, foreground, refreshToken, requests) {
        if (!privacyConsented || !visible || !foreground) return@LaunchedEffect
        var interactive = false
        while (true) {
            val location = WeatherLocationBridge.locate(prompt = interactive)
            if (location != null) hasPermission = location.granted
            val place = location?.place
            interactive = if (place == null) {
                fallback = needsLocation
                requests.receive()
                true
            } else {
                val source = WeatherRepository.Source.from(prefs.getString("weather_source", "fusion"))
                val force = interactive
                val loaded = withContext(ioDispatcher) { WeatherStore.ensureLoaded(place, source, force) }
                fallback = WeatherData(loaded = true, apiError = loaded == null)
                withTimeoutOrNull(WeatherStore.nextCheckDelayMs()) { requests.receive() } != null
            }
        }
    }

    val requestLocation: () -> Unit = remember(requests, privacyConsented, visible, foreground) {
        { if (privacyConsented && visible && foreground) requests.trySend(Unit) }
    }
    val locationAllowed = privacyConsented && visible && hasPermission
    val weather = if (locationAllowed) snapshot?.toCardData() ?: fallback else needsLocation
    return Triple(weather, locationAllowed, requestLocation)
}
