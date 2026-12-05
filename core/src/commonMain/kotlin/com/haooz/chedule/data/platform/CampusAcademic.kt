package com.haooz.chedule.data.platform

import com.haooz.chedule.data.model.Course
import com.haooz.chedule.data.util.todayLocalDate
import kotlin.concurrent.Volatile
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.datetime.LocalDate
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.minus
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

enum class CampusField {
    Date, Time, Location, Campus, Teacher, Seat, ExamType, CourseCode, CourseCredit, Grade, GradePoint,
    Year, Term, Class, College, Note, Book, Author, Publisher, Isbn, Price, Balance, CardNumber, Amount,
    Type, Usage, Estimate, Status, Address, Phone, Person, Account, Device, Mac, Ip, Traffic, Fee,
    RequiredCredit, EarnedCredit, Gpa, FollowDate, Department, Category, ClassHours, Download, Upload, Order,
    PendingBalance, MissingCredit, MakeupGrade, RetakeGrade, SuggestedYear, SuggestedTerm, BookInfo, Resit, CourseName,
}

data class CampusDetail(val field: CampusField, val value: String)
data class CampusRecord(val title: String, val details: List<CampusDetail>, val id: String = "")
data class CampusCardResult(val card: CampusRecord, val transactions: List<CampusRecord>, val historyAvailable: Boolean)
data class CampusRequirement(
    val record: CampusRecord,
    val children: List<CampusRequirement>,
    val courseSource: CampusRequirementSource?,
)
data class CampusRequirementSource(val nodeId: String, val studentKey: String, val elective: Boolean)
data class CampusAcademicResult(
    val summary: CampusRecord?,
    val grades: List<CampusRecord>,
    val requirements: List<CampusRequirement>,
)
data class CampusTerm(val year: Int, val term: Int) {
    val code: String get() = if (term == 1) "3" else "12"
}
data class CampusSchedule(val courses: List<Course>, val studentName: String)

internal fun details(vararg values: Pair<CampusField, String>): List<CampusDetail> =
    values.mapNotNull { (field, value) -> value.trim().takeIf { it.isNotEmpty() }?.let { CampusDetail(field, it) } }

internal fun JsonElement?.records(): List<JsonObject> = (this as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }

internal inline fun <T> campusAttempt(block: () -> T): T? = try {
    block()
} catch (cancelled: CancellationException) {
    throw cancelled
} catch (_: Exception) {
    null
}

fun currentCampusTerm(date: LocalDate = todayLocalDate()): CampusTerm =
    if (date.month.ordinal >= 7) CampusTerm(date.year, 1) else CampusTerm(date.year - 1, 2)

fun campusDefaultRange(today: LocalDate = todayLocalDate()): Pair<LocalDate, LocalDate> =
    (today - DatePeriod(days = 30)) to today

fun campusCardRange(studentId: String, today: LocalDate = todayLocalDate()): Pair<LocalDate, LocalDate> {
    val year = (studentId.trim().take(2).toIntOrNull()?.plus(2000) ?: today.year).coerceIn(2000, today.year)
    return minOf(LocalDate(year, 6, 1), today) to today
}

class CampusAcademic {
    private data class ExamCache(
        val account: CampusCredentials, val term: CampusTerm, val timestamp: Long, val records: List<CampusRecord>,
    )

    companion object {
        private val examLock = Mutex()
        @Volatile
        private var examCache: ExamCache? = null

        internal fun clearExamCache() {
            examCache = null
        }
    }

    suspend fun exams(credentials: CampusCredentials, term: CampusTerm, force: Boolean = false): List<CampusRecord> =
        examLock.withLock {
            val now = Clock.System.now().toEpochMilliseconds()
            val cache = examCache
            if (!force && cache != null && cache.account === credentials && cache.term == term &&
                now - cache.timestamp in 0..5.minutes.inWholeMilliseconds
            ) return@withLock cache.records
            fetchExams(credentials, term).also { examCache = ExamCache(credentials, term, now, it) }
        }

    private suspend fun fetchExams(credentials: CampusCredentials, term: CampusTerm): List<CampusRecord> {
        val session = CampusCas().academic(credentials)
        val payload = session.form(
            "$ACADEMIC/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105",
            pageFields("100") + mapOf("xnm" to term.year.toString(), "xqm" to term.code),
        ).campusJson()
        return payload["items"].records().map { row ->
            CampusRecord(row.string("kcmc"), details(
                CampusField.Time to row.string("kssj"), CampusField.Location to row.string("cdmc"),
                CampusField.Campus to row.string("cdxqmc"), CampusField.Seat to row.string("zwh"),
                CampusField.CourseCode to row.string("kch"), CampusField.Teacher to row.string("jsxx"),
                CampusField.Class to row.string("jxbmc"), CampusField.College to row.string("kkxy"),
                CampusField.CourseCredit to row.string("xf"), CampusField.ExamType to row.string("ksfs"),
                CampusField.Type to row.string("ksmc"), CampusField.Note to row.string("bz1"),
                CampusField.Resit to row.string("cxbj").takeIf { it.isNotBlank() && it != "否" }.orEmpty(),
            ))
        }
    }

    suspend fun academicStatus(credentials: CampusCredentials): CampusAcademicResult {
        val session = CampusCas().academic(credentials)
        val grades = gradeRows(session).map { grade ->
            CampusRecord(grade.string("kcmc"), details(
                CampusField.Grade to grade.string("cj"), CampusField.GradePoint to grade.string("jd"),
                CampusField.CourseCredit to grade.string("xf"), CampusField.Teacher to grade.string("jsxm"),
                CampusField.Year to grade.string("xnmmc"), CampusField.Term to grade.string("xqmmc"),
                CampusField.CourseCode to grade.string("kch"), CampusField.Category to grade.string("kclbmc"),
                CampusField.Type to grade.string("kcxzmc"), CampusField.Department to grade.string("kkbmmc"),
                CampusField.Note to grade.string("bz"),
            ))
        }
        val result = campusAttempt { loadRequirements(session, credentials.studentId) }
        return CampusAcademicResult(result?.first, grades, result?.second.orEmpty())
    }

    private suspend fun loadRequirements(
        session: CampusSession,
        studentId: String,
    ): Pair<CampusRecord, List<CampusRequirement>> {
        val response = session.get("$ACADEMIC/xsxy/xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515&layout=default")
        if (!response.isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, response.code)
        val text = markupText(response.text)
        fun match(pattern: String): String = Regex(pattern).find(text)?.groupValues?.get(1).orEmpty()
        val summary = CampusRecord("", details(
            CampusField.Gpa to match("""GPA）?[：:]?\s*([\d.]+)"""),
            CampusField.RequiredCredit to match("""最低毕业学分[：:]?\s*([\d.]+)"""),
            CampusField.EarnedCredit to match("""已获得总学分[：:]?\s*([\d.]+)"""),
        ))
        val html = response.text
        val ids = Regex("""<li\b[^>]*>""", RegexOption.IGNORE_CASE).findAll(html)
            .map { htmlAttributes(it.value) }.filter { it["id"].orEmpty().startsWith("li") }
            .associate { it["id"].orEmpty().drop(2) to it["fxfyqjd_id"].orEmpty().removePrefix("li").removePrefix("p") }
        val tagOptions = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
        val studentKey = Regex("""<input\b[^>]*>""", RegexOption.IGNORE_CASE).findAll(html)
            .map { htmlAttributes(it.value) }.firstOrNull { it["name"] == "xh_id" }?.get("value")
            ?.takeIf(String::isNotBlank) ?: studentId
        val courseSources = Regex("""<div\b([^>]*)>\s*<p\b([^>]*)>""", tagOptions).findAll(html)
            .mapNotNull { wrapper ->
                val div = htmlAttributes(wrapper.groupValues[1])
                val id = div["xfyqjd_id"]?.takeIf(String::isNotBlank) ?: return@mapNotNull null
                val paragraphId = htmlAttributes(wrapper.groupValues[2])["id"]?.removePrefix("p")
                    ?: return@mapNotNull null
                paragraphId to CampusRequirementSource(id, studentKey, div["jdkcsx"] == "2")
            }.toMap()
        val tags = Regex("""<p\b([^>]*)>(.*?)</p>""", tagOptions)
        val groups = tags.findAll(html).mapNotNull { match ->
            val attrs = htmlAttributes(match.groupValues[1])
            if (!attrs["class"].orEmpty().split(Regex("\\s+")).contains("title1")) return@mapNotNull null
            val key = attrs["id"].orEmpty().removePrefix("p")
            val name = markupText(match.groupValues[2].split(Regex("""&nbsp;|&#160;|<br\b[^>]*>""",
                RegexOption.IGNORE_CASE), limit = 2).first())
                .substringBefore("最低毕业学分")
                .replace(Regex("""["']\s*\+\s*["']?"""), "")
                .trim(' ', '"', '\'')
            if (name.isBlank() || key !in ids) return@mapNotNull null
            val required = attrs["yqzdxf"].orEmpty()
            val earned = attrs["yxxf"].orEmpty()
            val missing = required.toDoubleOrNull()?.let { (it - (earned.toDoubleOrNull() ?: 0.0)).coerceAtLeast(0.0) }
            CampusRecord(name, details(
                CampusField.RequiredCredit to required,
                CampusField.EarnedCredit to earned,
                CampusField.MissingCredit to missing?.toString().orEmpty(),
            ), key)
        }.associateBy(CampusRecord::id).values.toList()

        val indexed = groups.map(CampusRecord::id).toSet()
        val children = groups.groupBy { ids[it.id] }
        fun node(group: CampusRecord, path: Set<String>): CampusRequirement {
            val descendants = children[group.id].orEmpty().filter { it.id !in path && it.id != group.id }
            val source = (courseSources[group.id] ?: CampusRequirementSource(group.id, studentKey, false))
                .takeIf { descendants.isEmpty() && it.nodeId != "zgzsxx" }
            return CampusRequirement(group, descendants.map { node(it, path + group.id) }, source)
        }
        val roots = groups.filter { ids[it.id] !in indexed }.map { node(it, emptySet()) }
        return summary to roots.singleOrNull()?.children.orEmpty().ifEmpty { roots }
    }

    suspend fun requirementCourses(
        credentials: CampusCredentials,
        source: CampusRequirementSource,
    ): List<CampusRecord> {
        val session = CampusCas().academic(credentials)
        val operation = if (source.elective) "FKcxx" else "Kcxx"
        val response = session.form(
            "$ACADEMIC/xsxy/xsxyqk_cxJxzxjhxfyq$operation.html",
            mapOf("xfyqjd_id" to source.nodeId, "xh_id" to source.studentKey),
        )
        if (!response.isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, response.code)
        if (response.text.contains("用户登录")) throw CampusFailure(CampusFailure.Kind.Session)
        val rows = Json.parseToJsonElement(response.text) as? JsonArray
            ?: throw CampusFailure(CampusFailure.Kind.Response)
        return rows.records().map { row ->
            CampusRecord(row.string("KCMC"), details(
                CampusField.Status to row.string("XDZT"), CampusField.CourseCode to row.string("KCH"),
                CampusField.Year to row.string("XNMC"), CampusField.Term to row.string("XQMMC"),
                CampusField.CourseCredit to row.string("XF"), CampusField.ClassHours to row.string("XSXXXX"),
                CampusField.Type to row.string("KCXZMC"), CampusField.Category to row.string("KCLBMC"),
                CampusField.Grade to row.string("CJ"), CampusField.GradePoint to row.string("JD"),
                CampusField.MakeupGrade to row.string("MBKCJ").ifBlank { row.string("CXCJ1") },
                CampusField.RetakeGrade to row.string("MCXCJ").ifBlank { row.string("CXCJ2") },
                CampusField.SuggestedYear to row.string("JYXDXNMC"), CampusField.SuggestedTerm to row.string("JYXDXQMC"),
            ))
        }
    }

    suspend fun textbookTerms(credentials: CampusCredentials): List<CampusTerm> {
        val grades = gradeRows(CampusCas().academic(credentials))
        val initial = credentials.studentId.take(4).toIntOrNull()?.takeIf { it in 2000..2100 }
            ?: credentials.studentId.take(2).toIntOrNull()?.plus(2000)
        val current = currentCampusTerm()
        val historical = grades.mapNotNull { record ->
            val year = Regex("""20\d{2}""").find(record.string("xnmmc"))?.value?.toIntOrNull()
            val term = record.string("xqmmc").toIntOrNull()
            if (year != null && term != null && term in 1..2) CampusTerm(year, term) else null
        }
        val enrollment = initial?.takeIf { it in (current.year - 8)..current.year }
        val terms = if (enrollment == null) emptyList() else (enrollment..current.year).flatMap { y ->
            (1..(if (y == current.year) current.term else 2)).map { CampusTerm(y, it) }
        }
        return (terms + historical + current).distinct().sortedWith(compareByDescending<CampusTerm> { it.year }.thenByDescending { it.term })
    }

    suspend fun textbooks(credentials: CampusCredentials, term: CampusTerm): List<CampusRecord> {
        val session = CampusCas().academic(credentials)
        val response = session.get(withQuery(
            "$ACADEMIC/xsxk/tjxkyzb_cxXkResultTjxkYzb.html?doType=query",
            pageFields("1500") + mapOf("xkxnm" to term.year.toString(), "xkxqm" to term.code),
        ))
        if (!response.isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, response.code)
        if (response.text.contains("用户登录")) throw CampusFailure(CampusFailure.Kind.Session)
        val json = campusAttempt { Json.parseToJsonElement(response.text) }
        if (json != null) {
            val rows = if (json is JsonObject) (json["items"] ?: json["rows"] ?: json["data"]).records() else json.records()
            return rows.flatMap { row ->
                fun first(vararg keys: String) = keys.firstNotNullOfOrNull { row.string(it).takeIf(String::isNotBlank) }.orEmpty()
                val course = first("kcmc", "课程名称", "课程")
                val packed = first("jcxx", "教材信息", "教材")
                val title = first("jcmc", "教材名称", "教材名", "bookName")
                val fields = details(
                    CampusField.Author to first("zz", "zzmc", "作者", "author"),
                    CampusField.Publisher to first("cbs", "cbsmc", "出版社", "publisher"),
                    CampusField.Isbn to first("isbn", "ISBN", "书号"), CampusField.CourseCode to first("kch", "课程号"),
                    CampusField.Teacher to first("jsxm", "jzgxm", "教师", "老师"),
                    CampusField.Price to first("dj", "jg", "定价", "单价"), CampusField.Note to course,
                )
                if (packed.isNotBlank()) campusBookEntries(packed, fields)
                else if (title.isNotBlank()) listOf(CampusRecord(markupText(title), fields))
                else emptyList()
            }
        }
        val table = Regex("""<table\b.*?</table>""", setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE))
            .findAll(response.text).map { parseTable(it.value, ::bookCellText) }.maxByOrNull { it.size }
            ?: parseTable(response.text, ::bookCellText)
        if (table.size < 2) return emptyList()
        val columns = table.first()
        return table.drop(1).flatMap { row ->
            val labelled = columns.zip(row)
            fun lookup(vararg keys: String) = labelled.firstOrNull { (key, _) -> keys.any(key::contains) }?.second.orEmpty()
            val textbook = lookup("教材信息", "教材名称", "教材名", "教材")
            campusBookEntries(textbook, details(
                CampusField.Note to lookup("课程名称", "课程名"), CampusField.Author to lookup("作者", "主编"),
                CampusField.Publisher to lookup("出版社"), CampusField.Isbn to lookup("ISBN", "书号"),
                CampusField.Price to lookup("定价", "单价"), CampusField.CourseCode to lookup("课程号", "课程代码"),
            ))
        }
    }

    suspend fun timetable(credentials: CampusCredentials, term: CampusTerm): CampusSchedule {
        val session = CampusCas().academic(credentials)
        val response = session.form("$ACADEMIC/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151",
            mapOf("xnm" to term.year.toString(), "xqm" to term.code)).campusJson()
        if ("kbList" !in response) throw CampusFailure(CampusFailure.Kind.Response)
        val colors = mutableMapOf<String, Long>()
        val courses = response["kbList"].records().mapIndexed { i, row ->
            val name = row.string("kcmc")
            val weekday = row.string("xqj").toIntOrNull()
            val sections = parseCampusRanges(row.string("jc"), 30)
            val weeks = parseCampusRanges(row.string("zcd"), 53)
            if (name.isBlank() || weekday == null || weekday !in 1..7 || sections.isEmpty() || weeks.isEmpty()) {
                throw CampusFailure(CampusFailure.Kind.Response)
            }
            Course(
                id = "xzit-" + term.year + "-" + term.term + "-" + i,
                name = name, classroom = row.string("cdmc"), teacher = row.string("xm"), dayOfWeek = weekday,
                startSection = sections.first(), endSection = sections.last(),
                startWeek = weeks.first(), endWeek = weeks.last(), weekType = Course.WEEK_TYPE_ALL,
                selectedWeeks = weeks, colorRes = colors.getOrPut(row.string("kch").ifBlank { name }) {
                    Course.courseColors[colors.size % Course.courseColors.size]
                },
            )
        }
        return CampusSchedule(courses, (response["xsxx"] as? JsonObject)?.string("XM").orEmpty())
    }

    internal suspend fun controlProfile(credentials: CampusCredentials): ControlStudentProfile {
        val session = CampusCas().academic(credentials)
        val term = currentCampusTerm()
        val response = session.form(
            "$ACADEMIC/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151",
            mapOf("xnm" to term.year.toString(), "xqm" to term.code),
        ).campusJson()
        val student = response["xsxx"] as? JsonObject ?: throw CampusFailure(CampusFailure.Kind.Response)
        val returnedId = student.string("XH")
        require(returnedId.isBlank() || returnedId == credentials.studentId)
        val page = campusAttempt {
            session.get("$ACADEMIC/xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801&layout=default")
                .takeIf { it.isSuccessful }?.text
        }.orEmpty()
        val values = Regex(
            """<label\b[^>]*>(.*?)</label>(?:(?!<label\b).)*?class\s*=\s*["'][^"']*\bform-control-static\b[^"']*["'][^>]*>(.*?)</[^>]+>""",
            setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL),
        ).findAll(page).associate { markupText(it.groupValues[1]) to markupText(it.groupValues[2]) }
        fun field(label: String) = values.entries.firstOrNull { label in it.key }?.value.orEmpty()
        return ControlStudentProfile(student.string("XM"), field("学院名称"), student.string("BJMC"), field("专业名称"))
    }

    private suspend fun gradeRows(session: CampusSession): List<JsonObject> {
        val resource = "$ACADEMIC/cjcx/cjcx_cxDgXscj.html"
        session.get("$resource?gnmkdm=N305005")
        return session.form("$resource?doType=query&gnmkdm=N305005",
            pageFields("500") + mapOf("xnm" to "", "xqm" to "")).campusJson()["items"].records()
    }

    private fun pageFields(limit: String) = mapOf(
        "_search" to "false", "queryModel.showCount" to limit, "queryModel.currentPage" to "1",
        "queryModel.sortName" to "", "queryModel.sortOrder" to "asc", "time" to "0",
    )
}

internal fun parseCampusRanges(text: String, max: Int): List<Int> {
    val ranges = Regex("""(\d+)(?:\s*[-–－至]\s*(\d+))?\s*(?:[周节])?\s*(?:[（(]([单双])(?:周)?[）)])?""")
    return ranges.findAll(text).flatMap { match ->
        val first = match.groupValues[1].toIntOrNull() ?: return@flatMap emptySequence()
        val end = match.groupValues[2].toIntOrNull() ?: first
        val parity = match.groupValues[3]
        if (first !in 1..max || end !in first..max) return@flatMap emptySequence()
        (first..end).asSequence().filter { parity.isEmpty() || if (parity == "单") it % 2 == 1 else it % 2 == 0 }
    }.distinct().sorted().toList()
}

private val bookLineBreak = Regex("""<br\s*/?>""", RegexOption.IGNORE_CASE)

private fun bookCellText(value: String): String = unescapeMarkup(value).replace(bookLineBreak, "\n")
    .lineSequence().map(::markupText).filter(String::isNotBlank).joinToString("\n")

internal fun campusBookEntries(value: String, common: List<CampusDetail>): List<CampusRecord> {
    val books = mutableListOf<List<String>>()
    for (line in bookCellText(value).lineSequence()) {
        val parts = line.split('/', '／').map(String::trim).filter(String::isNotBlank)
        if (parts.isEmpty()) continue
        val previous = books.lastOrNull()
        fun resemblesName(text: String) = text.length in 2..5 && text.all { it in '\u4e00'..'\u9fff' }
        if (previous?.size == 2 && parts.size >= 3 && resemblesName(previous[1]) &&
            resemblesName(parts.first()) && parts.drop(1).any { "出版社" in it || "版" in it }
        ) {
            books[books.lastIndex] = previous + parts
        } else {
            books.add(parts)
        }
    }
    return books.map { parts ->
        CampusRecord(parts.first(), common + details(CampusField.BookInfo to parts.drop(1).joinToString(" · ")))
    }
}

internal fun parseTable(html: String, cellText: (String) -> String = ::markupText): List<List<String>> {
    val options = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    return Regex("""<tr\b[^>]*>(.*?)</tr>""", options).findAll(html).map { row ->
        Regex("""<t[dh]\b[^>]*>(.*?)</t[dh]>""", options).findAll(row.groupValues[1])
            .map { cellText(it.groupValues[1]) }.toList()
    }.filter { it.size > 1 }.toList()
}

class CampusCard {
    suspend fun query(credentials: CampusCredentials, start: LocalDate, end: LocalDate): CampusCardResult {
        val entry = "$PORTAL/yikat-detail"
        val session = CampusCas().portal(credentials, entry)
        val headers = mapOf("Referer" to entry)
        val result = session.get("$PORTAL/api/yikat/info", headers).campusJson()
        val cardData = result["data"] as? JsonArray
        if (cardData == null) {
            NexioLog.d("CampusCard", "Unexpected card information response (code=${result.string("code").toIntOrNull()})")
            throw CampusFailure(CampusFailure.Kind.Response)
        }
        val balance = cardData.firstOrNull() as? JsonObject ?: throw CampusFailure(CampusFailure.Kind.Empty)
        val page = campusAttempt {
            session.form("$PORTAL/api/yikat/consumerList", mapOf(
                "currentPage" to "1", "pageNumber" to "50", "kssj" to start.toString(), "jssj" to end.toString(), "jylx" to "",
            ), headers).campusJson()["data"] as? JsonObject
        }
        val rows = page?.get("items").records().sortedByDescending { it.string("jysj") }
        val currentBalance = if (end >= todayLocalDate()) {
            rows.firstOrNull()?.string("ye").orEmpty().ifBlank { balance.string("ye") }
        } else balance.string("ye")
        val ledgerBalance = currentBalance.toDoubleOrNull()
        val pendingBalance = if (ledgerBalance != null && end >= todayLocalDate() && rows.isNotEmpty()) {
            rows.takeWhile { row ->
                row.string("zd").contains("前置机") &&
                    row.string("ye").toDoubleOrNull()?.let { kotlin.math.abs(it - ledgerBalance) <= 0.005 } == true
            }.sumOf { it.string("jye").toDoubleOrNull() ?: 0.0 }.toString()
        } else ""
        return CampusCardResult(
            CampusRecord("", details(
                CampusField.Balance to currentBalance, CampusField.CardNumber to balance.string("kh"),
                CampusField.PendingBalance to pendingBalance,
            )),
            rows.map { row ->
                CampusRecord(row.string("shdm").ifBlank { row.string("zd") }, details(
                    CampusField.Time to row.string("jysj"), CampusField.Amount to row.string("jye"),
                    CampusField.Type to row.string("jylxm"), CampusField.Location to row.string("zd"),
                ))
            },
            page?.get("items") is JsonArray,
        )
    }
}
