package com.haooz.chedule.data.platform

import com.haooz.chedule.data.holiday.HolidayManager
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.plus

data class CampusPowerUsage(val date: LocalDate, val amount: String)
data class CampusPowerResult(val room: String, val balance: String, val totalUsage: String, val estimate: Int?, val readings: List<CampusPowerUsage>)

class CampusPower(private val roomDirectory: ByteArray, private val chinaEncoding: ByteArray) {
    private data class Room(val endpoint: String, val label: String, val account: String, val password: String)
    private val roomIndex by lazy {
        roomDirectory.decodeToString().lineSequence().mapNotNull { line ->
            val fields = line.split('\t', limit = 5)
            if (fields.size == 5) fields[0].uppercase() to Room(fields[1], fields[2], fields[3], fields[4]) else null
        }.toMap()
    }

    fun isKnownRoom(id: String): Boolean = normalize(id) in roomIndex

    suspend fun query(id: String, firstDate: LocalDate, lastDate: LocalDate): CampusPowerResult {
        if (firstDate > lastDate) {
            throw CampusFailure(CampusFailure.Kind.Response)
        }
        val room = roomIndex[normalize(id)] ?: throw CampusFailure(CampusFailure.Kind.Room)
        val session = CampusSession()
        val data = when (room.endpoint) {
            "zx", "cn" -> legacy(session, room, firstDate, lastDate)
            "dxq" -> dxq(session, room, firstDate, lastDate)
            else -> throw CampusFailure(CampusFailure.Kind.Room)
        }
        val samples = data.readings.distinctBy { it.date }.sortedByDescending { it.date }
        val holidays = HolidayManager.loadAllByYear()
        val recent = samples.asSequence().filter {
            HolidayManager.entriesForDate(holidays, it.date).none { entry -> entry.type == HolidayManager.TYPE_HOLIDAY }
        }.mapNotNull { it.amount.toDoubleOrNull()?.takeIf { value -> value.isFinite() && value > 0 } }.take(7).toList()
        val estimate = data.balance.toDoubleOrNull()?.takeIf(Double::isFinite)?.let { balance ->
            if (recent.size >= 7) floor(balance / recent.average()).toInt() else null
        }
        return data.copy(readings = samples, estimate = estimate)
    }

    private suspend fun legacy(session: CampusSession, room: Room, start: LocalDate, end: LocalDate): CampusPowerResult {
        val endpoint = "http://211.87.126.94/" + room.endpoint
        val extension = if (room.endpoint == "zx") "fwps" else "fwp"
        val loginPage = decode(session.get("$endpoint/"))
        val challenge = Regex("""g_pswSession\s*=\s*(\d+)""").find(loginPage)?.groupValues?.get(1)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val secret = campusLegacyMd5(campusLegacyMd5(room.password + challenge))
        val loggedIn = decode(session.form(
            "$endpoint/chkuser.$extension",
            mapOf("login_type" to "accountId", "login_roomName" to room.label, "login_roomID" to room.account, "password" to secret),
            mapOf("Referer" to "$endpoint/", "X-Requested-With" to "XMLHttpRequest"),
        ))
        if (!Regex("""success["']?\s*:\s*true""").containsMatchIn(loggedIn)) throw CampusFailure(CampusFailure.Kind.SignIn)
        val today = com.haooz.chedule.data.util.todayLocalDate()
        val currentMonth = LocalDate(today.year, today.month, 1)
        var balance = ""
        var monthUsage = ""
        suspend fun queryMonth(date: LocalDate): String =
            decode(session.get("$endpoint/consumeHistory.$extension?nYear=" + date.year + "&nMonth=" + (date.month.ordinal + 1)))
        fun metrics(html: String): Map<String, String> {
            val tables = Regex("""<table\b.*?</table>""", setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL))
                .findAll(html).filter { it.value.contains("帐户余额") }.minByOrNull { it.value.length }?.value ?: html
            val rows = parseTable(tables)
            val endOfLabels = rows.indexOfFirst { row -> row.any { it.contains("本月剩余") } }
            return if (endOfLabels >= 0 && endOfLabels < rows.lastIndex) rows[endOfLabels].zip(rows[endOfLabels + 1]).toMap() else emptyMap()
        }
        val readings = mutableListOf<CampusPowerUsage>()
        var month = LocalDate(start.year, start.month, 1)
        val last = LocalDate(end.year, end.month, 1)
        val options = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
        while (month <= last) {
            val page = queryMonth(month)
            if (month == currentMonth) {
                val metrics = metrics(page)
                balance = metrics.entries.firstOrNull { it.key.contains("本月剩余") }?.value.orEmpty()
                monthUsage = metrics.entries.firstOrNull { it.key.contains("本月用电") }?.value.orEmpty()
            }
            Regex("""<td\b[^>]*table-td[^>]*>(.*?)</td>""", options).findAll(page).forEach { cell ->
                val spans = Regex("""<span\b[^>]*>(.*?)</span>""", options).findAll(cell.groupValues[1])
                    .map { markupText(it.groupValues[1]) }.toList()
                val date = campusReadingDate(spans.firstOrNull().orEmpty(), month.year)
                val amount = numberIn(spans.getOrNull(1).orEmpty())
                if (date != null && date in start..end && amount.isNotBlank()) readings.add(CampusPowerUsage(date, amount))
            }
            month = month.plus(DatePeriod(months = 1))
        }
        if (currentMonth !in LocalDate(start.year, start.month, 1)..last) {
            val metrics = metrics(queryMonth(currentMonth))
            balance = metrics.entries.firstOrNull { it.key.contains("本月剩余") }?.value.orEmpty()
            monthUsage = metrics.entries.firstOrNull { it.key.contains("本月用电") }?.value.orEmpty()
        }
        if (balance.isBlank()) throw CampusFailure(CampusFailure.Kind.Response)
        fun normalizeMetric(value: String): String {
            val number = numberIn(value)
            return if (room.endpoint == "cn") number.toDoubleOrNull()?.let { decimal(it / 0.54) }.orEmpty() else number
        }
        return CampusPowerResult(room.label, normalizeMetric(balance), normalizeMetric(monthUsage), null, readings)
    }

    private suspend fun dxq(session: CampusSession, room: Room, start: LocalDate, end: LocalDate): CampusPowerResult {
        val root = "http://211.87.126.249/dxq/"
        val roomNumber = room.account.takeIf { it.length >= 4 } ?: throw CampusFailure(CampusFailure.Kind.Room)
        val building = roomNumber.take(2)
        val floor = roomNumber.take(4)
        suspend fun post(html: String, selectedFloor: String, selectedRoom: String, submit: Boolean): String {
            val state = namedInputs(html).filterKeys { it.startsWith("__VIEWSTATE") || it == "__EVENTVALIDATION" }
            if (state["__VIEWSTATE"].isNullOrBlank()) throw CampusFailure(CampusFailure.Kind.Protocol)
            val query = state + mapOf("drlouming" to building, "drceng" to selectedFloor, "drfangjian" to selectedRoom, "radio" to "allR")
            val touch = if (submit) mapOf("ImageButton1.x" to "30", "ImageButton1.y" to "12") else emptyMap()
            return decode(session.form(root, query + touch))
        }
        val landing = decode(session.get(root))
        val selectedBuilding = post(landing, "", "", false)
        val selectedFloor = post(selectedBuilding, floor, "", false)
        val result = post(selectedFloor, floor, roomNumber, true)
        val amounts = Regex("""<span[^>]*class=["'][^"']*number\s+orange[^"']*["'][^>]*>\s*([-\d.]+)""", RegexOption.IGNORE_CASE)
            .findAll(result).map { it.groupValues[1] }.toList()
        val balance = amounts.getOrNull(2) ?: Regex("""<h6\b[^>]*>(.*?)</h6>""", RegexOption.DOT_MATCHES_ALL)
            .find(result)?.let { Regex("""[-]?\d+(?:\.\d+)?""").findAll(markupText(it.groupValues[1])).lastOrNull()?.value }
            ?: throw CampusFailure(CampusFailure.Kind.Response)
        val history = root + "allRecord.aspx"
        val initial = decode(session.get(history))
        val inputs = namedInputs(initial).filterKeys { it.startsWith("__") }
        if (inputs["__VIEWSTATE"].isNullOrBlank()) throw CampusFailure(CampusFailure.Kind.Protocol)
        val firstPage = decode(session.form(history, inputs + mapOf(
            "__EVENTTARGET" to "", "__EVENTARGUMENT" to "", "txtstart" to start.toString(),
            "txtend" to end.toString(), "btnser" to "查询",
        )))
        val pageCount = Regex("""共\s*(\d+)\s*页""").find(markupText(firstPage))?.groupValues?.get(1)?.toIntOrNull()?.coerceIn(1, 400) ?: 1
        val rows = mutableListOf<CampusPowerUsage>()
        fun readPage(html: String) {
            parseTable(html).forEach { row ->
                val date = campusReadingDate(row.first(), start.year)
                val usage = numberIn(row.getOrNull(2).orEmpty())
                if (date != null && date in start..end && usage.isNotBlank()) rows.add(CampusPowerUsage(date, usage))
            }
        }
        readPage(firstPage)
        for (index in 2..pageCount) readPage(decode(session.get("$history?pu=$index")))
        return CampusPowerResult(room.label, balance, decimal(rows.distinctBy { it.date }.sumOf { it.amount.toDoubleOrNull() ?: 0.0 }), null, rows)
    }

    private fun decode(result: HttpResult): String {
        if (!result.isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, result.code)
        val text = result.text
        if (!Regex("gbk|gb2312|gb18030", RegexOption.IGNORE_CASE).containsMatchIn(result.header("Content-Type").orEmpty()) &&
            '\uFFFD' !in text
        ) return text
        val bytes = result.bytes
        var i = 0
        return buildString {
            while (i < bytes.size) {
                val lead = bytes[i++].toInt() and 255
                if (lead <= 0x7f) append(lead.toChar()) else {
                    val tail = bytes.getOrNull(i)?.toInt()?.and(255)
                    if (lead !in 0x81..0xfe || tail == null || tail !in 0x40..0xfe || tail == 0x7f) {
                        append('\uFFFD')
                    } else {
                        i++
                        val position = ((lead - 0x81) * 190 + tail - 0x40 - if (tail > 0x7f) 1 else 0) * 2
                        val low = chinaEncoding.getOrNull(position)?.toInt()?.and(255) ?: 253
                        val high = chinaEncoding.getOrNull(position + 1)?.toInt()?.and(255) ?: 255
                        append((high shl 8 or low).toChar())
                    }
                }
            }
        }
    }

    private fun normalize(id: String): String = id.trim().uppercase()
    private fun numberIn(text: String): String = Regex("""[-]?\d+(?:\.\d+)?""").find(text)?.value.orEmpty()
    private fun decimal(value: Double): String = (value.times(100).roundToInt() / 100.0).toString()
}

private fun campusReadingDate(text: String, fallbackYear: Int): LocalDate? {
    val date = Regex("""(?:(\d{4})[-/年])?(\d{1,2})[-/月](\d{1,2})""").find(text) ?: return null
    val year = date.groupValues[1].toIntOrNull() ?: fallbackYear
    return campusAttempt { LocalDate(year, date.groupValues[2].toInt(), date.groupValues[3].toInt()) }
}

/** MD5 here is the required challenge format of the legacy electricity portal. */
internal fun campusLegacyMd5(text: String): String {
    val input = text.encodeToByteArray()
    val padded = ByteArray(((input.size + 8) / 64 + 1) * 64)
    input.copyInto(padded)
    padded[input.size] = 0x80.toByte()
    val bitCount = input.size.toLong() * 8
    repeat(8) { padded[padded.size - 8 + it] = (bitCount ushr (it * 8)).toByte() }
    val shifts = intArrayOf(7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21)
    val state = intArrayOf(0x67452301, 0xefcdab89.toInt(), 0x98badcfe.toInt(), 0x10325476)
    val words = IntArray(16)
    for (offset in padded.indices step 64) {
        for (index in words.indices) {
            words[index] = (0..3).fold(0) { word, byte ->
                word or ((padded[offset + index * 4 + byte].toInt() and 255) shl (byte * 8))
            }
        }
        var a = state[0]
        var b = state[1]
        var c = state[2]
        var d = state[3]
        for (i in 0..63) {
            val f: Int
            val g: Int
            when (i / 16) {
                0 -> { f = (b and c) or (b.inv() and d); g = i }
                1 -> { f = (d and b) or (d.inv() and c); g = (5 * i + 1) % 16 }
                2 -> { f = b xor c xor d; g = (3 * i + 5) % 16 }
                else -> { f = c xor (b or d.inv()); g = (7 * i) % 16 }
            }
            val constant = (abs(sin((i + 1).toDouble())) * 4294967296.0).toLong().toInt()
            val next = b + (a + f + constant + words[g]).rotateLeft(shifts[(i / 16) * 4 + i % 4])
            a = d
            d = c
            c = b
            b = next
        }
        state[0] += a
        state[1] += b
        state[2] += c
        state[3] += d
    }
    return state.joinToString("") { word -> (0..3).joinToString("") { ((word ushr (it * 8)) and 255).toString(16).padStart(2, '0') } }
}
