package com.haooz.chedule.data.platform

import kotlin.concurrent.Volatile
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject

class CampusCredentials(val studentId: String, val password: String)

interface CampusCredentialStore {
    fun load(): CampusCredentials?
    fun save(credentials: CampusCredentials?)
}

object CampusAccount {
    @Volatile
    private var storage: CampusCredentialStore? = null
    private val account = MutableStateFlow<CampusCredentials?>(null)
    val credentials = account.asStateFlow()

    fun install(store: CampusCredentialStore) {
        storage = store
        account.value = runCatching { store.load() }.getOrNull()
    }

    suspend fun signIn(studentId: String, password: String) {
        val credentials = CampusCredentials(studentId.trim(), password)
        if (credentials.studentId.isBlank() || password.isEmpty()) throw CampusFailure(CampusFailure.Kind.SignIn)
        CampusCas().authenticate(credentials)
        storage?.save(credentials)
        val previous = account.value
        account.value = credentials
        if (previous != null && previous.studentId != credentials.studentId) CampusServiceCache.clear(previous)
        XzitControlReporting.signedIn(credentials)
    }

    fun signOut() {
        val previous = account.value
        account.value = null
        storage?.save(null)
        CampusCas.clearSession()
        CampusAcademic.clearExamCache()
        if (previous != null) {
            CampusServiceCache.clear(previous)
            XzitControlReporting.signedOut(previous)
        }
    }
}

internal class CampusCas {
    private data class ActiveSession(val owner: CampusCredentials, val time: Long, val session: CampusSession)
    private data class RestTicket(val owner: CampusCredentials, val time: Long, val url: String)

    companion object {
        private val lock = Mutex()
        private val restLock = Mutex()
        @Volatile
        private var active: ActiveSession? = null
        @Volatile
        private var activeTicket: RestTicket? = null

        fun clearSession() {
            active = null
            activeTicket = null
        }
    }

    suspend fun authenticate(credentials: CampusCredentials) {
        try {
            authenticatedSession(credentials)
        } catch (failure: CampusFailure) {
            if (campusAttempt { ticketGrantingUrl(CampusSession(), credentials) } == null) throw failure
        }
    }

    suspend fun authenticatedSession(credentials: CampusCredentials): CampusSession = lock.withLock {
        val now = Clock.System.now().toEpochMilliseconds()
        val cached = active
        if (cached != null && cached.owner === credentials && now - cached.time in 0..15.minutes.inWholeMilliseconds) {
            return@withLock cached.session.forkWithCasSession()
        }
        val session = CampusSession()
        webLogin(session, credentials, null)
        if (session.hasCasSession()) active = ActiveSession(credentials, now, session.forkWithCasSession())
        session
    }

    suspend fun academic(credentials: CampusCredentials): CampusSession {
        val restSession = CampusSession()
        if (activeTicket?.owner === credentials &&
            campusAttempt { restLogin(restSession, credentials, ACADEMIC_SSO) } == true
        ) return restSession
        try {
            val session = authenticatedSession(credentials)
            val response = session.get(ACADEMIC_SSO)
            if (response.isSuccessful && !looksLikeLogin(response.text)) return session
        } catch (failure: CampusFailure) {
            if (campusAttempt { restLogin(restSession, credentials, ACADEMIC_SSO) } == true) return restSession
            throw failure
        }
        if (campusAttempt { restLogin(restSession, credentials, ACADEMIC_SSO) } == true) return restSession
        throw CampusFailure(CampusFailure.Kind.Session)
    }

    suspend fun portal(credentials: CampusCredentials, entry: String): CampusSession {
        val session = CampusSession()
        val redirect = campusAttempt { session.get(entry, follow = false).header("Location") }
        val service = redirect?.let {
            val login = resolveCampusUrl(entry, it)
            val target = parseCampusUrl(login)
            val advertised = queryValue(login, "service")
            val serviceUrl = advertised?.let(::parseCampusUrl)
            val expected = parseCampusUrl(entry)
            if (target?.host == "ca.xzit.edu.cn" && target.path == "/cas/login" &&
                expected != null && serviceUrl?.host == expected.host && serviceUrl.suffix == expected.suffix &&
                serviceUrl.port in setOf("", "80", "443")
            ) advertised else null
        } ?: entry
        if (campusAttempt { restLogin(session, credentials, service) } == true) return session
        webLogin(session, credentials, service)
        return session
    }

    private suspend fun restLogin(session: CampusSession, credentials: CampusCredentials, service: String): Boolean {
        val url = ticketGrantingUrl(session, credentials) ?: return false
        val ticket = session.form(url, mapOf("service" to service), follow = false)
        val token = ticket.text.trim()
        if (!ticket.isSuccessful || !token.startsWith("ST-")) {
            restLock.withLock { if (activeTicket?.url == url) activeTicket = null }
            return false
        }
        val destination = session.get(withQuery(service, mapOf("ticket" to token)))
        return destination.isSuccessful && !looksLikeLogin(destination.text)
    }

    private suspend fun ticketGrantingUrl(session: CampusSession, credentials: CampusCredentials): String? =
        restLock.withLock {
            val now = Clock.System.now().toEpochMilliseconds()
            val previous = activeTicket
            if (previous != null && previous.owner === credentials && now - previous.time in 0..15.minutes.inWholeMilliseconds) {
                return@withLock previous.url
            }
            val url = requestTicketGrantingUrl(session, credentials) ?: return@withLock null
            activeTicket = RestTicket(credentials, now, url)
            url
        }

    private suspend fun requestTicketGrantingUrl(session: CampusSession, credentials: CampusCredentials): String? {
        val endpoint = "$CAS/v1/tickets"
        val response = session.form(endpoint, mapOf("username" to credentials.studentId, "password" to credentials.password), follow = false)
        if (response.code != 201) return null
        val location = response.header("Location")
            ?: Regex("""action=["']([^"']+)""").find(response.text)?.groupValues?.get(1)
            ?: return null
        val ticketUrl = parseCampusUrl(resolveCampusUrl(endpoint, location)) ?: return null
        if (ticketUrl.host != "ca.xzit.edu.cn" || !ticketUrl.path.startsWith("/cas/v1/tickets/TGT-")) return null
        return "https://ca.xzit.edu.cn" + ticketUrl.suffix
    }

    private fun looksLikeLogin(text: String): Boolean = text.contains("用户登录") ||
        Regex("""<input\b[^>]*name=["']execution["']""", RegexOption.IGNORE_CASE).containsMatchIn(text)

    private suspend fun webLogin(session: CampusSession, credentials: CampusCredentials, service: String?) {
        val loginUrl = if (service == null) "$CAS/login" else withQuery("$CAS/login", mapOf("service" to service))
        val page = session.get(loginUrl)
        val execution = Regex("""<input\b[^>]*>""", RegexOption.IGNORE_CASE)
            .findAll(page.text).map { htmlAttributes(it.value) }.firstOrNull { it["name"] == "execution" }?.get("value")
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val key = session.get("$CAS/v2/getPubKey").campusJson()
        val fields = mapOf(
            "username" to credentials.studentId,
            "password" to encryptCampusPassword(credentials.password, key.string("modulus"), key.string("exponent")),
            "execution" to execution,
            "_eventId" to "submit",
        )
        val response = session.form(loginUrl, fields, headers = mapOf("Referer" to loginUrl), follow = false)
        val location = response.header("Location")
        if (response.code in 300..399 && !location.isNullOrEmpty()) {
            // 通用登录验证 CAS 会话。跳转后的门户连通性由对应服务页检查。
            if (service == null && session.hasCasSession()) return
            val destination = resolveCampusUrl(loginUrl, location)
            val accepted = session.get(destination)
            if (accepted.isSuccessful && !looksLikeLogin(accepted.text)) return
        } else if (service == null && response.isSuccessful && !looksLikeLogin(response.text)) {
            return
        }
        if (response.text.contains("验证码") && !response.text.contains("密码不正确")) {
            throw CampusFailure(CampusFailure.Kind.Captcha)
        }
        throw CampusFailure(CampusFailure.Kind.SignIn)
    }
}

data class CampusResetAccount(val studentId: String, val label: String)
data class CampusResetChallenge(val token: String, val accounts: List<CampusResetAccount>)

class CampusPasswordReset {
    private val session = CampusSession()
    private val base = "http://ca.xzit.edu.cn:81/im"
    private val reset = "$base/V3/securitycenter/findPwd"

    suspend fun sendCode(phone: String) {
        session.get("$reset/index.zf")
        checkReset(session.form("$reset/byPhone.zf", mapOf("phone" to phone, "validCode" to "0")))
    }

    suspend fun verifyCode(phone: String, code: String): CampusResetChallenge {
        val result = checkReset(session.form("$reset/validateCodePhone.zf", mapOf("phone" to phone, "yzm" to code)))
        val accounts = (result["multipleAccountList"] as? JsonArray).orEmpty().mapNotNull {
            (it as? JsonObject)?.let { account -> CampusResetAccount(account.string("zgh"), account.string("jsxx")) }
                ?.takeIf { account -> account.studentId.isNotBlank() }
        }
        val token = result.string("validateID")
        if (token.isBlank() || accounts.isEmpty()) throw CampusFailure(CampusFailure.Kind.Sms)
        return CampusResetChallenge(token, accounts)
    }

    suspend fun resetPassword(phone: String, studentId: String, token: String, password: String) {
        if (password.length < 10 || !password.any(Char::isUpperCase) || !password.any(Char::isLowerCase) ||
            !password.any(Char::isDigit) || !password.any { !it.isLetterOrDigit() && !it.isWhitespace() }
        ) throw CampusFailure(CampusFailure.Kind.Password)
        val publicKey = session.get("$base/securitycenter/findPwd/getPublicKey.zf").text.trim().split(';')
        if (publicKey.size < 2) throw CampusFailure(CampusFailure.Kind.Protocol)
        checkReset(session.form("$reset/updatePwdPhone.zf", mapOf(
            "zgh" to studentId, "phone" to phone, "validateID" to token,
            "subNewPwd" to encryptCampusPassword(password, publicKey[0], publicKey[1]),
        )))
    }

    private fun checkReset(result: HttpResult): JsonObject = result.campusJson().also {
        if (it.string("code") != "0") throw CampusFailure(CampusFailure.Kind.Sms)
    }
}

/** The CAS form expects the legacy JS RSA representation: reversed UTF-16 words, little-endian blocks and no padding marker. */
internal fun encryptCampusPassword(password: String, modulusHex: String, exponentHex: String): String {
    val modulus = modulusHex.trim().trimStart('0')
    val exponent = exponentHex.trim().toUIntOrNull(16) ?: throw CampusFailure(CampusFailure.Kind.Protocol)
    if (modulus.length !in 16..1024 || exponent !in 1u..0x10001u || modulus.any { it.digitToIntOrNull(16) == null }) {
        throw CampusFailure(CampusFailure.Kind.Protocol)
    }
    val words = (modulus.length + 3) / 4
    val size = words + 1
    val n = IntArray(size)
    modulus.reversed().chunked(4).forEachIndexed { i, value -> n[i] = value.reversed().toInt(16) }
    val reversed = password.reversed()
    return reversed.chunked(2 * (words - 1)).joinToString(" ") { chunk ->
        var base = IntArray(size)
        chunk.forEachIndexed { i, char ->
            if (i % 2 == 0) base[i / 2] = char.code else base[i / 2] = base[i / 2] or (char.code shl 8)
        }
        for (i in 0 until size - 1) {
            base[i + 1] += base[i] ushr 16
            base[i] = base[i] and 0xffff
        }
        var output = IntArray(size).also { it[0] = 1 }
        var power = exponent
        while (power > 0u) {
            if (power and 1u != 0u) output = multiplyMod(output, base, n)
            power = power shr 1
            if (power != 0u) base = multiplyMod(base, base, n)
        }
        output.reversed().joinToString("") { it.toString(16).padStart(4, '0') }.trimStart('0').ifEmpty { "0" }
    }
}

private fun multiplyMod(left: IntArray, right: IntArray, modulus: IntArray): IntArray {
    val result = IntArray(modulus.size)
    val factor = left.copyOf()
    for (word in right) {
        for (bit in 0..15) {
            if ((word and (1 shl bit)) != 0) addMod(result, factor, modulus)
            addMod(factor, factor, modulus)
        }
    }
    return result
}

private fun addMod(value: IntArray, add: IntArray, modulus: IntArray) {
    var carry = 0
    for (i in value.indices) {
        val sum = value[i] + add[i] + carry
        value[i] = sum and 0xffff
        carry = sum ushr 16
    }
    val firstDifference = value.indices.reversed().firstOrNull { value[it] != modulus[it] }
    if (firstDifference != null && value[firstDifference] < modulus[firstDifference]) return
    var borrow = 0
    for (i in value.indices) {
        val difference = value[i] - modulus[i] - borrow
        value[i] = difference and 0xffff
        borrow = if (difference < 0) 1 else 0
    }
}
