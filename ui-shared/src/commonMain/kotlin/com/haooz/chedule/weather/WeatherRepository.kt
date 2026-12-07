package com.haooz.chedule.weather

import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.data.storage.AppStorage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlin.time.Clock

// 徐州工程学院中心校区，OpenStreetMap way 450524286（WGS84）。
private val CampusWeatherPlace = WeatherPlace(latitude = 34.19514, longitude = 117.29657)

/**
 * 天气编排：并发拉多源 → 融合 → 缓存。
 *
 * 任一来源返回数据即可生成快照。
 */
private object WeatherRepository {

    suspend fun load(): WeatherSnapshot? = coroutineScope {
        val place = CampusWeatherPlace
        val nowMs = Clock.System.now().toEpochMilliseconds()
        val nowEpochSec = nowMs / 1000

        val openMeteo = async {
            runCatching { OpenMeteoWeather.fetch(place, nowEpochSec) }.getOrNull()
        }
        // 小米天气与中国天气网按区县码查询。Open-Meteo 直接使用校区经纬度。
        val located = runCatching { XiaomiWeather.locate(place) }.getOrNull()
        val xiaomi = located?.let { city ->
            async { runCatching { XiaomiWeather.fetch(place, city) }.getOrNull() }
        }
        val weatherCn = located?.areaId?.let { areaId ->
            async { runCatching { WeatherCnWeather.fetch(areaId) }.getOrNull() }
        }

        val collected = listOfNotNull(
            xiaomi?.await(),
            openMeteo.await(),
            weatherCn?.await(),
        ).map { if (it.utcOffsetSec == null) it.copy(utcOffsetSec = 28_800) else it }

        WeatherFusion.merge(place, collected, nowEpochSec, nowMs)
    }
}

/**
 * 天气缓存 —— 卡片、详情页、顶栏徽标共用同一份数据。
 *
 * 缓存策略（唯一刷新规则）：查到即落盘；15 分钟内不重复联网；仅在应用前台判定过期；
 * 打开应用时已过期则立刻重拉，未过期直接用缓存。
 */
object WeatherStore {

    /** 缓存有效期：超过这个时长才算「过期」，才允许联网。 */
    const val CACHE_TTL_MS: Long = 15 * 60 * 1000L

    /** 落盘快照的最长保留时间，超过一天当没有缓存。 */
    private const val CACHE_MAX_AGE_MS: Long = 24 * 60 * 60 * 1000L

    /** 拉取失败后的重试间隔；只在应用前台空转时用得到。 */
    private const val RETRY_MS: Long = 60 * 1000L

    /** 前台轮询的最小间隔，防止时间戳异常时循环空转。 */
    private const val MIN_TICK_MS: Long = 5 * 1000L

    private const val PREFS = "weather_prefs"
    private const val KEY_SNAPSHOT = "weather_cache_v1"
    private const val KEY_LOADED_AT = "weather_cache_at"
    private const val KEY_PLACE = "weather_cache_place"
    private const val KEY_SOURCE = "weather_cache_source"
    private const val KEY_LEGACY_SOURCE_PREFERENCE = "weather_source"
    private const val FUSION_CACHE_SOURCE = "fusion"

    private val _snapshot = MutableStateFlow<WeatherSnapshot?>(null)
    val snapshot: StateFlow<WeatherSnapshot?> = _snapshot.asStateFlow()

    private val _loading = MutableStateFlow(false)
    val loading: StateFlow<Boolean> = _loading.asStateFlow()

    private val _failed = MutableStateFlow(false)
    val failed: StateFlow<Boolean> = _failed.asStateFlow()

    private val mutex = Mutex()
    private val campusCacheKey = "${CampusWeatherPlace.latitude},${CampusWeatherPlace.longitude}"

    /** 快照的「出生时刻」（最近一次成功联网）。 */
    private var loadedAtMs = 0L

    /** 最近一次尝试（成功或失败）的时刻，只用来算重试间隔。 */
    private var lastAttemptAtMs = 0L
    private var lastAttemptOk = true

    /** 落盘快照只还原一次；没还原成功（存储未就绪）也不反复重试。 */
    private var restored = false

    init {
        // 对象第一次被引用时就还原：卡片要立刻有数据
        runCatching { ensureRestored() }
    }

    /**
     * 距下一次检查的毫秒数，宿主前台循环据此 `delay`。
     *
     * 有新鲜快照 → 到过期为止（最多 [CACHE_TTL_MS]）；刚拉失败 → [RETRY_MS] 后重试；无数据 → 尽快。
     */
    fun nextCheckDelayMs(): Long {
        ensureRestored()
        val now = Clock.System.now().toEpochMilliseconds()
        if (!lastAttemptOk && lastAttemptAtMs > 0L) {
            return (lastAttemptAtMs + RETRY_MS - now).coerceIn(MIN_TICK_MS, RETRY_MS)
        }
        val anchor = if (loadedAtMs > 0L) loadedAtMs else lastAttemptAtMs
        if (anchor <= 0L) return MIN_TICK_MS
        return (anchor + CACHE_TTL_MS - now).coerceIn(MIN_TICK_MS, CACHE_TTL_MS)
    }

    suspend fun requestRefresh(): WeatherSnapshot? = ensureLoaded(force = true)

    internal suspend fun ensureLoaded(force: Boolean = false): WeatherSnapshot? {
        ensureRestored()
        return mutex.withLock {
            val cached = _snapshot.value
            if (!force && cached != null && isFresh()) return@withLock cached
            _loading.value = true
            try {
                val result = withContext(ioDispatcher) { WeatherRepository.load() }
                lastAttemptAtMs = Clock.System.now().toEpochMilliseconds()
                lastAttemptOk = result != null
                if (result != null) {
                    _snapshot.value = result
                    _failed.value = false
                    loadedAtMs = lastAttemptAtMs
                    // 落盘切到 IO，避免主线程 KV 事务在动画中掉帧。
                    withContext(ioDispatcher) { persist(result) }
                } else {
                    // 拉不到就留着旧快照：过期归过期，总比空一块强（下一轮会重试）
                    _failed.value = true
                }
                result
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                lastAttemptAtMs = Clock.System.now().toEpochMilliseconds()
                lastAttemptOk = false
                _failed.value = true
                null
            } finally {
                _loading.value = false
            }
        }
    }

    private fun isFresh(): Boolean {
        val at = loadedAtMs
        if (at <= 0L) return false
        return Clock.System.now().toEpochMilliseconds() - at < CACHE_TTL_MS
    }

    // ── 落盘 ────────────────────────────────────────────────────────────

    private fun ensureRestored() {
        if (restored) return
        // 存储未就绪时不还原也不置位，留待下次访问；否则会丢失落盘数据。
        if (!AppStorage.isReady) return
        restored = true
        runCatching {
            val prefs = AppStorage.store(PREFS)
            if (prefs.contains("last_lnglat") || prefs.contains("last_location_name") ||
                prefs.contains(KEY_LEGACY_SOURCE_PREFERENCE)
            ) {
                prefs.edit {
                    remove("last_lnglat")
                    remove("last_location_name")
                    remove(KEY_LEGACY_SOURCE_PREFERENCE)
                }
            }
            val raw = prefs.getString(KEY_SNAPSHOT, "")
            val at = prefs.getLong(KEY_LOADED_AT, 0L)
            if (raw.isEmpty() || at <= 0L) return@runCatching
            val now = Clock.System.now().toEpochMilliseconds()
            if (prefs.getString(KEY_PLACE, "") != campusCacheKey ||
                prefs.getString(KEY_SOURCE, "") != FUSION_CACHE_SOURCE ||
                now - at > CACHE_MAX_AGE_MS
            ) {
                clearPersisted()
                return@runCatching
            }
            val cached = decodeWeatherSnapshot(raw) ?: return@runCatching
            _snapshot.value = cached
            loadedAtMs = at
            lastAttemptAtMs = at
            lastAttemptOk = true
        }
    }

    private fun persist(snapshot: WeatherSnapshot) {
        if (!AppStorage.isReady) return
        runCatching {
            val raw = encodeWeatherSnapshot(snapshot)
            AppStorage.store(PREFS).edit {
                putString(KEY_SNAPSHOT, raw)
                putLong(KEY_LOADED_AT, loadedAtMs)
                putString(KEY_PLACE, campusCacheKey)
                putString(KEY_SOURCE, FUSION_CACHE_SOURCE)
            }
        }
    }

    private fun clearPersisted() {
        if (!AppStorage.isReady) return
        runCatching {
            AppStorage.store(PREFS).edit {
                remove(KEY_SNAPSHOT)
                remove(KEY_LOADED_AT)
                remove(KEY_PLACE)
                remove(KEY_SOURCE)
            }
        }
    }
}
