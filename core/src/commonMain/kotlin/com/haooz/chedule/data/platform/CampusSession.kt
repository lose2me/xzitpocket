package com.haooz.chedule.data.platform

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive

internal const val CAS = "https://ca.xzit.edu.cn/cas"
internal const val ACADEMIC = "http://jwglxt.xzit.edu.cn/jwglxt"
internal const val ACADEMIC_SSO = "http://jwglxt.xzit.edu.cn/sso/zfiotlogin"
internal const val PORTAL = "https://myu.xzit.edu.cn"
internal const val CAMPUS_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/146.0.0.0 Safari/537.36"

internal fun JsonObject.string(key: String): String = (get(key) as? JsonPrimitive)?.content?.takeUnless { it == "null" }.orEmpty()

internal fun HttpResult.campusJson(): JsonObject {
    if (!isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, code)
    if (text.contains("用户登录") && text.trimStart().startsWith("<")) {
        throw CampusFailure(CampusFailure.Kind.Session)
    }
    return campusAttempt { Json.parseToJsonElement(text.trim().removePrefix("\uFEFF")) as? JsonObject }
        ?: throw CampusFailure(CampusFailure.Kind.Response)
}

class CampusFailure(val kind: Kind, val status: Int? = null) : Exception() {
    enum class Kind { SignIn, Session, Captcha, Server, Response, Protocol, Room, Sms, Password, Empty, CampusNetwork, Rejected }
}

internal fun formEncode(fields: Map<String, String>): String = fields.entries.joinToString("&") {
    percentEncode(it.key) + "=" + percentEncode(it.value)
}

internal fun percentEncode(value: String): String = buildString {
    value.encodeToByteArray().forEach { byte ->
        val n = byte.toInt() and 255
        val char = n.toChar()
        if (char in 'a'..'z' || char in 'A'..'Z' || char in '0'..'9' || char in "-._~") {
            append(char)
        } else {
            append('%')
            append("0123456789ABCDEF"[n shr 4])
            append("0123456789ABCDEF"[n and 15])
        }
    }
}

internal fun percentDecode(value: String): String {
    val bytes = ArrayList<Byte>(value.length)
    var index = 0
    while (index < value.length) {
        val char = value[index]
        val n = if (char == '%' && index + 2 < value.length) value.substring(index + 1, index + 3).toIntOrNull(16) else null
        if (n != null) {
            bytes.add(n.toByte())
            index += 3
        } else {
            (if (char == '+') " " else char.toString()).encodeToByteArray().forEach(bytes::add)
            index++
        }
    }
    return bytes.toByteArray().decodeToString()
}

internal fun withQuery(url: String, fields: Map<String, String>): String =
    url + (if ('?' in url) "&" else "?") + formEncode(fields)

internal fun queryValue(url: String, key: String): String? = url.substringAfter('?', "")
    .substringBefore('#').split('&')
    .firstOrNull { it.substringBefore('=') == key }
    ?.substringAfter('=', "")?.let(::percentDecode)

private val absoluteUrl = Regex("""^(https?)://([a-zA-Z0-9.-]+)(?::([0-9]+))?([/?#].*)?$""")

internal data class CampusUrl(val scheme: String, val host: String, val port: String, val suffix: String) {
    val origin: String get() = "$scheme://$host" + port.takeIf(String::isNotEmpty)?.let { ":$it" }.orEmpty()
    val path: String get() = suffix.substringBefore('?').substringBefore('#').ifEmpty { "/" }
}

internal fun parseCampusUrl(url: String): CampusUrl? {
    if (url.any { it.isWhitespace() || it.isISOControl() || it == '\\' }) return null
    val parts = absoluteUrl.matchEntire(url)?.groupValues ?: return null
    return CampusUrl(parts[1], parts[2].lowercase(), parts[3], parts[4])
}

private fun CampusUrl.upgraded(): CampusUrl =
    if (scheme == "http" && port.isEmpty() && (host == "ca.xzit.edu.cn" || host == "myu.xzit.edu.cn")) {
        copy(scheme = "https")
    } else this

internal fun resolveCampusUrl(base: String, reference: String): String {
    val url = parseCampusUrl(base) ?: throw CampusFailure(CampusFailure.Kind.Protocol)
    val target = reference.trim()
    return when {
        target.startsWith("https://") || target.startsWith("http://") -> target
        target.startsWith("//") -> url.scheme + ":" + target
        target.startsWith("/") -> url.origin + target
        target.startsWith("?") -> url.origin + url.path + target
        target.contains("://") || target.any { it.isISOControl() || it == '\\' } ->
            throw CampusFailure(CampusFailure.Kind.Protocol)
        else -> {
            val parts = mutableListOf<String>()
            (url.path.substringBeforeLast('/') + "/" + target).split('/').forEach {
                when (it) {
                    "", "." -> Unit
                    ".." -> if (parts.isNotEmpty()) parts.removeAt(parts.lastIndex) else Unit
                    else -> parts.add(it)
                }
            }
            url.origin + "/" + parts.joinToString("/")
        }
    }
}

private val campusHosts = setOf(
    "ca.xzit.edu.cn", "jwglxt.xzit.edu.cn", "myu.xzit.edu.cn", "hqgl.xzit.edu.cn",
    "pgzlbz.xzit.edu.cn", "211.65.116.214", "211.87.126.147", "211.87.126.94", "211.87.126.249",
)

internal class CampusSession(
    private val http: HttpService = createHttpService(HttpTimeouts(15, 20, 30, followRedirects = false)),
) {
    private data class Cookie(
        val name: String,
        val value: String,
        val domain: String,
        val path: String,
        val hostOnly: Boolean,
        val secure: Boolean,
    )
    private val cookies = mutableListOf<Cookie>()
    private val combinedCookies = Regex(""",\s*(?=[^;,=\s]+=[^;,]*)""")

    private fun Cookie.isCasSession(): Boolean =
        name.uppercase() in setOf("TGC", "CASTGC") && value.isNotBlank() &&
            (domain == "ca.xzit.edu.cn" || (!hostOnly && domain == "xzit.edu.cn"))

    fun hasCasSession(): Boolean = cookies.any { it.isCasSession() }

    fun forkWithCasSession(): CampusSession = CampusSession(http).also { fork ->
        fork.cookies.addAll(cookies.filter { it.isCasSession() }.map { cookie ->
            cookie.copy(domain = "ca.xzit.edu.cn", hostOnly = true, secure = true)
        })
    }

    suspend fun get(url: String, headers: Map<String, String> = emptyMap(), follow: Boolean = true): HttpResult =
        send("GET", url, null, null, headers, follow)

    suspend fun form(
        url: String,
        fields: Map<String, String>,
        headers: Map<String, String> = emptyMap(),
        follow: Boolean = true,
    ): HttpResult = send("POST", url, formEncode(fields), "application/x-www-form-urlencoded", headers, follow)

    suspend fun json(url: String, body: String, headers: Map<String, String> = emptyMap()): HttpResult =
        send("POST", url, body, "application/json", headers, follow = false)

    suspend fun send(
        method: String,
        url: String,
        body: String? = null,
        type: String? = null,
        headers: Map<String, String> = emptyMap(),
        follow: Boolean = true,
    ): HttpResult {
        var target = url
        var verb = method
        var payload = body
        var contentType = type
        var customHeaders = headers
        repeat(10) {
            val actual = parseCampusUrl(target)?.upgraded() ?: throw CampusFailure(CampusFailure.Kind.Protocol)
            if (actual.host !in campusHosts) throw CampusFailure(CampusFailure.Kind.Protocol)
            target = actual.origin + actual.suffix
            val result = try {
                http.request(verb, target, payload, contentType, requestHeaders(actual, customHeaders))
            } catch (failure: Exception) {
                if (failure is kotlinx.coroutines.CancellationException) throw failure
                NexioLog.d("CampusService", "Transport to ${actual.host} failed (${failure::class.simpleName})")
                throw CampusFailure(CampusFailure.Kind.CampusNetwork)
            }
            result.headerValues("Set-Cookie").flatMap { it.split(combinedCookies) }.forEach { saveCookie(actual, it) }
            val location = result.header("Location")
            if (!follow || result.code !in listOf(301, 302, 303, 307, 308) || location.isNullOrBlank()) return result
            val next = resolveCampusUrl(target, location)
            if (parseCampusUrl(next)?.upgraded()?.origin != actual.origin) {
                if (result.code in listOf(307, 308) && payload != null) throw CampusFailure(CampusFailure.Kind.Protocol)
                customHeaders = emptyMap()
            }
            if (result.code in listOf(301, 302, 303) && verb != "GET") {
                verb = "GET"
                payload = null
                contentType = null
            }
            target = next
        }
        throw CampusFailure(CampusFailure.Kind.Protocol)
    }

    internal suspend fun upload(url: String, body: ByteArray, contentType: String): HttpResult {
        val parsed = parseCampusUrl(url) ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        // The upload endpoint is issued by the authenticated repair server. Do not forward campus cookies.
        if (parsed.scheme != "https" && parsed.host !in campusHosts) throw CampusFailure(CampusFailure.Kind.Protocol)
        return http.requestBytes("POST", url, body, contentType)
    }

    private fun requestHeaders(url: CampusUrl, headers: Map<String, String>): Map<String, String> {
        val applicable = cookies.filter {
            val domainMatches = url.host == it.domain || (!it.hostOnly && url.host.endsWith("." + it.domain))
            val pathMatches = url.path == it.path || url.path.startsWith(it.path.trimEnd('/') + "/")
            domainMatches && pathMatches && (!it.secure || url.scheme == "https")
        }
        val cookieHeader = applicable.sortedByDescending { it.path.length }.joinToString("; ") { it.name + "=" + it.value }
        return buildMap {
            put("User-Agent", CAMPUS_AGENT)
            if (cookieHeader.isNotEmpty()) put("Cookie", cookieHeader)
            putAll(headers)
        }
    }

    private fun saveCookie(url: CampusUrl, raw: String) {
        val parts = raw.split(';').map(String::trim)
        val pair = parts.firstOrNull()?.split('=', limit = 2) ?: return
        if (pair.size != 2 || pair[0].isBlank()) return
        val attributes = parts.drop(1).associate { it.substringBefore('=').lowercase() to it.substringAfter('=', "") }
        val domain = attributes["domain"]?.removePrefix(".")?.lowercase() ?: url.host
        if (domain != url.host && !url.host.endsWith("." + domain)) return
        if (domain != url.host && !domain.endsWith("xzit.edu.cn")) return
        val path = attributes["path"]?.takeIf { it.startsWith('/') } ?: url.path.substringBeforeLast('/').ifEmpty { "/" }
        cookies.removeAll { it.name == pair[0] && it.domain == domain && it.path == path }
        if (attributes["max-age"]?.toLongOrNull()?.let { it <= 0 } == true || pair[1].isEmpty()) return
        cookies.add(Cookie(pair[0], pair[1], domain, path, "domain" !in attributes, "secure" in attributes))
    }
}

internal fun htmlAttributes(tag: String): Map<String, String> =
    Regex("""([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^>\s]+))""")
        .findAll(tag).associate { match ->
            match.groupValues[1].lowercase() to unescapeMarkup(
                match.groups[2]?.value ?: match.groups[3]?.value ?: match.groupValues[4]
            )
        }

internal fun unescapeMarkup(value: String): String = value
    .replace("&quot;", "\"").replace("&#39;", "'").replace("&apos;", "'")
    .replace("&lt;", "<").replace("&gt;", ">").replace("&nbsp;", " ").replace("&amp;", "&")

internal fun markupText(value: String): String = unescapeMarkup(value.replace(Regex("<[^>]*>"), " "))
    .replace(Regex("""\s+"""), " ").trim()
