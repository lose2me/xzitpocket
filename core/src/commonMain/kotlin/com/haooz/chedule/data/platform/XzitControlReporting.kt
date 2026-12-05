package com.haooz.chedule.data.platform

import com.haooz.chedule.data.util.optString
import com.haooz.chedule.data.util.parseJsonObject
import kotlin.time.Clock
import kotlin.time.Instant
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

interface ControlDeviceIdentity {
    val platform: String
    fun publicKey(): String
    fun sign(message: String): String
    fun sha256(message: String): String
    fun randomToken(): String
    fun loadState(): String?
    fun saveState(value: String)
}

data class ControlStudentProfile(val name: String, val college: String, val className: String, val major: String) {
    internal val fields get() = listOf(name, college, className, major).map {
        it.replace(Regex("[\\s\\p{Cc}]+"), " ").trim().take(120)
    }
}

object XzitControlReporting {
    private val scope = CoroutineScope(SupervisorJob() + ioDispatcher)
    private var client: Client? = null

    fun install(identity: ControlDeviceIdentity) {
        client = Client(identity)
    }

    fun foreground() {
        val account = CampusAccount.credentials.value ?: return
        val active = client ?: return
        scope.launch { active.report(account, "foreground") }
    }

    fun signedIn(account: CampusCredentials) {
        val active = client ?: return
        scope.launch { active.report(account, null) }
    }

    fun serviceOpened(screen: String) {
        val account = CampusAccount.credentials.value ?: return
        val active = client ?: return
        scope.launch { active.report(account, "service_open", screen) }
    }

    fun signedOut(account: CampusCredentials) {
        val active = client ?: return
        scope.launch { active.logout(account.studentId) }
    }

    private data class Device(val installation: String, val serial: String, val token: String)
    private data class Session(
        val student: String,
        val access: String,
        val refresh: String,
        val expires: String,
        val profile: List<String>,
    ) {
        fun usable(): Boolean = runCatching { Instant.parse(expires) > Clock.System.now() }.getOrDefault(false)
    }

    private class ApiError(val code: String, val status: Int) : Exception(code)

    internal class Client(
        private val identity: ControlDeviceIdentity,
        private val http: HttpService = createHttpService(HttpTimeouts(5, 8, 12, followRedirects = false)),
        private val readProfile: suspend (CampusCredentials) -> ControlStudentProfile = { CampusAcademic().controlProfile(it) },
    ) {
        private val lock = Mutex()
        private var loaded = false
        private var installation: String? = null
        private var device: Device? = null
        private var session: Session? = null
        private var started: String? = null
        private var profileAccount: CampusCredentials? = null
        private var profile: List<String>? = null
        private var profileAttemptAt: Instant? = null

        suspend fun report(account: CampusCredentials, event: String?, screen: String? = null) = lock.withLock {
            if (!PrivacyConsent.consented.value || CampusAccount.credentials.value !== account) return@withLock
            try {
                restore()
                deliver(account, event, screen)
            } catch (failure: ApiError) {
                when {
                    failure.code in invalidDevice -> reset()
                    failure.status == 401 -> {
                        session = null
                        persist()
                    }
                }
                NexioLog.w("XzitControl", "Control report failed: ${failure.code}")
            } catch (failure: kotlinx.coroutines.CancellationException) {
                throw failure
            } catch (_: Exception) {
                NexioLog.w("XzitControl", "Control report unavailable")
            }
        }

        private suspend fun deliver(account: CampusCredentials, event: String?, screen: String?) {
            val student = account.studentId
            val registered = register(student)
            if (profileAccount !== account) {
                profileAccount = account
                profile = null
                profileAttemptAt = null
            }
            val now = Clock.System.now()
            if (profile == null && profileAttemptAt?.let { now - it < 5.minutes } != true) {
                profileAttemptAt = now
                profile = withTimeoutOrNull(5_000) { campusAttempt { readProfile(account).fields } }
            }
            if (!PrivacyConsent.consented.value || CampusAccount.credentials.value !== account) return
            val fields = profile ?: session?.takeIf { it.student == student }?.profile ?: List(4) { "" }
            val previous = session?.takeIf { it.student == student }
            val active = if (previous != null && previous.profile == fields) {
                if (previous.usable()) previous else refresh(registered, previous)
            } else null
            val authenticated = active ?: assertLogin(registered, student, fields).also { next ->
                session = next
                persist()
                send(next, "control_login_success")
            }
            if (started != student) {
                send(authenticated, "app_start")
                started = student
            } else if (event == "foreground") {
                send(authenticated, event)
            }
            if (event != null && event != "foreground" && CampusAccount.credentials.value === account) {
                send(authenticated, event, screen)
            }
        }

        suspend fun logout(student: String) = lock.withLock {
            try {
                restore()
                val existing = session?.takeIf { it.student == student } ?: return@withLock
                try {
                    if (PrivacyConsent.consented.value) {
                        val active = if (existing.usable()) existing else device?.let { refresh(it, existing) } ?: existing
                        campusAttempt { send(active, "logout") }
                        request("/auth/revoke", student, null, bearer(active))
                    }
                } finally {
                    session = null
                    started = null
                    profile = null
                    profileAccount = null
                    profileAttemptAt = null
                    persist()
                }
            } catch (failure: kotlinx.coroutines.CancellationException) {
                throw failure
            } catch (_: Exception) {
                NexioLog.w("XzitControl", "Control logout unavailable")
            }
        }

        private suspend fun register(student: String): Device {
            device?.let { return it }
            val id = installation ?: identity.randomToken().also { installation = it; persist() }
            val now = Clock.System.now().toString()
            val publicKey = identity.publicKey()
            val version = AppInfo.version
            val platform = identity.platform
            val result = request("/devices/register", student, buildJsonObject {
                put("installation_id", id)
                put("public_key", publicKey)
                put("platform", platform)
                put("app_version", version)
                put("created_at", now)
            }, mapOf("X-Device-Signature" to sign("xzitpocket-control-device", id, publicKey, platform, version, now)))
            return Device(id, result.required("device_serial"), result.required("device_token")).also {
                device = it
                persist()
            }
        }

        private suspend fun assertLogin(device: Device, student: String, profile: List<String>): Session {
            val authorization = mapOf("Authorization" to "Device ${device.token}")
            val challenge = request("/auth/challenges", student, null, authorization)
            val challengeId = challenge.required("challenge_id")
            val value = challenge.required("challenge")
            val alias = identity.sha256("xzitpocket-control|student|$student")
            val now = Clock.System.now().toString()
            val fields = listOf("xzitpocket-control-login", challengeId, value, device.serial, student, alias) + profile + now
            val result = request("/auth/assertions", student, buildJsonObject {
                put("challenge_id", challengeId)
                put("challenge", value)
                put("device_serial", device.serial)
                put("student_id", student)
                put("student_alias", alias)
                put("display_name", profile[0])
                put("college_name", profile[1])
                put("class_name", profile[2])
                put("major_name", profile[3])
                put("asserted_at", now)
            }, authorization + signedHeaders(device, now, sign(*fields.toTypedArray())))
            return parseSession(result, student, profile)
        }

        private suspend fun refresh(device: Device, previous: Session): Session? {
            val now = Clock.System.now().toString()
            val result = try {
                request("/auth/refresh", previous.student, buildJsonObject {
                    put("refresh_token", previous.refresh)
                }, signedHeaders(device, now, sign("xzitpocket-control-refresh", device.serial, previous.refresh, now)))
            } catch (error: ApiError) {
                if (error.code in invalidDevice || error.status !in setOf(400, 401)) throw error
                return null
            }
            return parseSession(result, previous.student, previous.profile).also {
                session = it
                persist()
            }
        }

        private suspend fun send(active: Session, event: String, screen: String? = null) {
            val body = JsonArray(listOf(buildJsonObject {
                put("event_id", identity.randomToken())
                put("type", event)
                put("occurred_at", Clock.System.now().toString())
                put("properties", buildJsonObject {
                    put("app_version", AppInfo.version)
                    put("platform", identity.platform)
                    screen?.let { put("screen", it) }
                })
            }))
            request("/telemetry/events", active.student, body, bearer(active))
        }

        private suspend fun request(path: String, student: String, body: JsonElement?, headers: Map<String, String>): JsonObject {
            val response = http.post(
                "${XzitControl.API}$path",
                body?.toString() ?: "{}",
                headers = headers + ("X-Student-ID" to student),
            )
            if (!response.isSuccessful) {
                val error = campusAttempt { parseJsonObject(response.text)["error"] as? JsonObject }
                throw ApiError(error?.optString("code").orEmpty(), response.code)
            }
            return parseJsonObject(response.text)
        }

        private fun restore() {
            if (loaded) return
            val saved = campusAttempt { identity.loadState()?.let(::parseJsonObject) }
            if (saved != null) {
                installation = saved.optString("installation").takeIf(String::isNotBlank)
                device = campusAttempt { Device(saved.required("installation"), saved.required("serial"), saved.required("device_token")) }
                session = (saved["session"] as? JsonObject)?.let { data ->
                    campusAttempt {
                        val fields = listOf("name", "college", "class_name", "major").map(data::optString)
                        parseSession(data, data.required("student"), fields)
                    }
                }
            }
            loaded = true
        }

        private fun persist() {
            identity.saveState(buildJsonObject {
                installation?.let { put("installation", it) }
                device?.let { value ->
                    put("serial", value.serial)
                    put("device_token", value.token)
                }
                session?.let { value ->
                    put("session", buildJsonObject {
                        put("student", value.student)
                        put("access_token", value.access)
                        put("refresh_token", value.refresh)
                        put("expires_at", value.expires)
                        listOf("name", "college", "class_name", "major").zip(value.profile).forEach { (key, field) ->
                            put(key, field)
                        }
                    })
                }
            }.toString())
        }

        private fun reset() {
            installation = null
            device = null
            session = null
            campusAttempt { persist() }
        }

        private fun sign(vararg lines: String): String {
            require(lines.none { it.any { char -> char in "\r\n\u0000" } })
            return identity.sign(lines.joinToString("\n"))
        }

        private fun JsonObject.required(key: String): String = optString(key).also { require(it.isNotBlank()) }

        private fun parseSession(result: JsonObject, student: String, fields: List<String>) = Session(
            student, result.required("access_token"), result.required("refresh_token"), result.required("expires_at"), fields,
        )

        private fun bearer(session: Session) = mapOf("Authorization" to "Bearer ${session.access}")

        private fun signedHeaders(device: Device, time: String, signature: String) = mapOf(
            "X-Device-Signature" to signature,
            "X-Device-Signed-At" to time,
            "X-Installation-ID" to device.installation,
        )

        private val invalidDevice = setOf("invalid_device_token", "device_not_found", "device_already_registered", "installation_exists")
    }
}
