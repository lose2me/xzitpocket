package com.haooz.chedule.data.platform

/**
 * 跨平台 HTTP 门面：各平台给实现（OkHttp / HttpURLConnection / NSURLSession）。
 * 勿换 Ktor（会升级 coroutines）；网络异常照常抛出，响应体一次性读入内存。
 */
interface HttpService {

    /**
     * GET，返回状态码与响应体。
     * @param maxBytes 响应体上限（<=0 不限制）；超出返回 [HttpResult.truncated]=true，实现须边读边计数、超限即中止。
     */
    suspend fun get(
        url: String,
        headers: Map<String, String> = emptyMap(),
        maxBytes: Long = -1,
    ): HttpResult

    /** POST，body 为 UTF-8 文本。 */
    suspend fun post(
        url: String,
        body: String,
        contentType: String = "application/json",
        headers: Map<String, String> = emptyMap(),
    ): HttpResult

    /**
     * 发送自定义 HTTP 方法。
     * @param body 为 null 表示无请求体
     */
    suspend fun request(
        method: String,
        url: String,
        body: String? = null,
        contentType: String? = null,
        headers: Map<String, String> = emptyMap(),
    ): HttpResult

    /** Requests a resource with a binary body, for example multipart uploads. */
    suspend fun requestBytes(
        method: String,
        url: String,
        body: ByteArray,
        contentType: String,
        headers: Map<String, String> = emptyMap(),
    ): HttpResult = throw UnsupportedOperationException("Binary requests are unavailable on this platform")

    /**
     * 流式 POST：每收到完整一行回调 [onLine]，供 AI SSE 显示思考中间态。
     * @param onLine 在 IO 线程调用，勿做耗时操作以免拖住读取；默认实现退化为一次性读完再切行（iOS）。
     */
    suspend fun streamPost(
        url: String,
        body: String,
        contentType: String = "application/json",
        headers: Map<String, String> = emptyMap(),
        onLine: suspend (String) -> Unit,
    ) {
        val result = post(url, body, contentType, headers)
        result.text.lineSequence().forEach { line ->
            if (line.isNotBlank()) onLine(line)
        }
    }
}

/**
 * 一次性读空的响应。
 *
 * @param truncated 是否因超出 `maxBytes` 而被截断。为 true 时 [bytes] 是不完整内容，
 *   调用方应视为失败，不要拿去解析。
 */
class HttpResult(
    val code: Int,
    val bytes: ByteArray,
    val truncated: Boolean = false,
    val headers: Map<String, List<String>> = emptyMap(),
) {
    val isSuccessful: Boolean get() = code in 200..299

    fun headerValues(name: String): List<String> = headers.entries
        .filter { it.key.equals(name, ignoreCase = true) }
        .flatMap { it.value }

    fun header(name: String): String? = headerValues(name).firstOrNull()

    /** 响应体按 UTF-8 解码。 */
    val text: String get() = bytes.decodeToString()

    override fun toString(): String =
        "HttpResult(code=$code, bytes=${bytes.size}${if (truncated) ", truncated" else ""})"
}

/**
 * 在读取过程中最多读 [maxBytes]：超限立即停手，返回（已读字节, 是否被截断）。
 *
 * 抽到 commonMain 是因为各平台实现需要同一套语义。用「按块收集再拼接」而不是
 * `ByteArrayOutputStream`（JVM 专有）。超限时保留到上限为止的字节并标记截断。
 *
 * @param read 每次调用读一段到给定缓冲区，返回读到的字节数，-1 表示流结束。
 */
internal fun readAtMost(maxBytes: Long, read: (ByteArray) -> Int): Pair<ByteArray, Boolean> {
    if (maxBytes <= 0) return ByteArray(0) to false
    val buffer = ByteArray(8192)
    val chunks = ArrayList<ByteArray>()
    var total = 0L
    var truncated = false
    while (true) {
        val n = read(buffer)
        if (n == -1) break
        total += n
        if (total > maxBytes) {
            // 只保留到上限为止，多出的部分丢弃
            val keep = (n - (total - maxBytes)).toInt()
            if (keep > 0) chunks.add(buffer.copyOf(keep))
            truncated = true
            break
        }
        chunks.add(buffer.copyOf(n))
    }
    val size = chunks.sumOf { it.size }
    val out = ByteArray(size)
    var pos = 0
    for (chunk in chunks) {
        chunk.copyInto(out, pos)
        pos += chunk.size
    }
    return out to truncated
}

/**
 * 超时配置（秒）。
 *
 * 迁移前每个调用点各自配超时，实测有 4 种组合：5/5、10/30、10/10+15、12/20+30。
 * 这里保留同样的粒度，不擅自统一。
 */
data class HttpTimeouts(
    val connectSeconds: Long = 10,
    val readSeconds: Long = 10,
    /** <=0 表示不设置（对应 OkHttp 不调 callTimeout）。 */
    val callSeconds: Long = 0,
    val followRedirects: Boolean = true,
)

/** 平台实现（Android→OkHttp / JVM→UrlConnection / iOS→NSURLSession）。外部请用 [createHttpService]。 */
expect fun createPlatformHttpService(timeouts: HttpTimeouts): HttpService

/** 统一创建各平台的 HTTP 实现。 */
fun createHttpService(timeouts: HttpTimeouts): HttpService = createPlatformHttpService(timeouts)
