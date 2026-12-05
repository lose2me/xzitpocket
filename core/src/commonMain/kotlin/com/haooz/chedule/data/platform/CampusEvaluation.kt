package com.haooz.chedule.data.platform

import kotlin.math.round
import kotlin.time.Clock
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

data class CampusEvaluationCourse(val title: String, val teacher: String, val submitted: Boolean)
data class CampusEvaluationTask(val title: String, val open: Boolean, val start: String, val end: String, val courses: List<CampusEvaluationCourse>)
data class CampusEvaluationResult(val submitted: Int, val skipped: Int)

class CampusEvaluation {
    private val gateway = "http://pgzlbz.xzit.edu.cn"
    private val quality = "http://211.65.116.214"
    private val root = "$quality:8085"
    private val path = "$root/api/xspj/xspj"

    suspend fun status(credentials: CampusCredentials): List<CampusEvaluationTask> {
        val (session, token) = login(credentials)
        return tasks(session, token).map { task ->
            CampusEvaluationTask(task.string("taskname"), task.string("currentStatus") == "进行中",
                task.string("starttime"), task.string("endtime"), courses(session, token, task.string("taskid")).map {
                    CampusEvaluationCourse(it.string("coursename"), it.string("teachername"), submitted(it))
                })
        }
    }

    suspend fun submitAll(credentials: CampusCredentials): CampusEvaluationResult {
        val (session, token) = login(credentials)
        val tasks = tasks(session, token).filter { it.string("currentStatus") == "进行中" }
        var completed = 0
        var skipped = 0
        for (task in tasks) {
            for (course in courses(session, token, task.string("taskid"))) {
                if (submitted(course)) {
                    skipped++
                    continue
                }
                val indicators = api(session, token, "getXspjTindexSystem", mapOf(
                    "indexid" to task.string("indexid"), "pjcoursetype" to course.string("pjcoursetype"),
                ))["pageData"].records()
                val leaves = flatten(indicators)
                if (leaves.isEmpty()) {
                    skipped++
                    continue
                }
                val (answers, total) = answers(leaves)
                val now = Clock.System.now().toLocalDateTime(TimeZone.currentSystemDefault())
                val stamp = now.date.toString() + " " + listOf(now.hour, now.minute, now.second).joinToString(":") { it.toString().padStart(2, '0') }
                val payload = buildJsonObject {
                    listOf("classno", "coursecode", "coursename", "jobnumber", "studentid", "studentname",
                        "teachername", "yearterm", "pjcoursetype", "courseorgcode", "courseorgname").forEach {
                        put(it, course[it] ?: JsonPrimitive(""))
                    }
                    put("taskid", task["taskid"] ?: JsonPrimitive(""))
                    put("totalscore", round(total * 100) / 100)
                    put("evaluateResult", JsonArray(answers))
                    put("commit_time", stamp)
                    course["pjjgid"]?.let { put("tevaluateResultid", it) }
                }
                val response = session.json("$path/saveStudentComment", JsonArray(listOf(payload)).toString(), headers(token)).campusJson()
                if (response.string("code") == "200") completed++ else skipped++
            }
        }
        return CampusEvaluationResult(completed, skipped)
    }

    private suspend fun login(credentials: CampusCredentials): Pair<CampusSession, String> {
        val session = CampusCas().authenticatedSession(credentials)
        val login = session.get("$gateway:8080/loginSSO")
        val userCode = Regex("""var\s+userCode\s*=\s*['"]([^'"]+)['"]""").find(login.text)?.groupValues?.get(1)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val integration = session.get(withQuery("$gateway:8070/loginSSO", mapOf("code" to userCode)), follow = false)
        val authentication = integration.headerValues("Set-Cookie").firstNotNullOfOrNull {
            Regex("""(?:^|[, ;])Authentication=([^; ,]+)""").find(it)?.groupValues?.get(1)
        } ?: throw CampusFailure(CampusFailure.Kind.Session)
        val request = buildJsonObject {
            put("userCode", credentials.studentId)
            put("role", "")
            put("url", "")
        }
        val encrypted = session.json("$gateway:8070/common/encrypt", request.toString(),
            mapOf("Authentication" to authentication)).campusJson().string("data").takeIf(String::isNotBlank)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val url = "$quality:8005/integration/loginSSO"
        val transit = session.get(withQuery(url, mapOf("code" to encrypted)), follow = false)
        val landing = transit.header("Location")?.let { resolveCampusUrl(url, it) }
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        if (parseCampusUrl(landing)?.path != "/ymtzjcpg") throw CampusFailure(CampusFailure.Kind.Protocol)
        val loginName = queryValue(landing, "loginname")?.takeIf(String::isNotBlank)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val result = session.form(withQuery("$root/manage/integration/doLogin", mapOf(
            "loginname" to loginName, "roleName" to queryValue(landing, "roleName").orEmpty(), "response500" to "false",
        )), emptyMap()).campusJson()
        val token = (result["data"] as? JsonObject)?.string("accessToken")?.takeIf(String::isNotBlank)
            ?: throw CampusFailure(CampusFailure.Kind.Session)
        return session to token
    }

    private fun headers(token: String) = mapOf("Authorization" to "Bearer$token", "Referer" to "$root/")

    private suspend fun api(session: CampusSession, token: String, action: String, query: Map<String, String> = emptyMap()): JsonObject {
        val url = "$path/$action".let { if (query.isEmpty()) it else withQuery(it, query) }
        val result = session.form(url, emptyMap(), headers(token), follow = false).campusJson()
        if (result.string("code") != "200") throw CampusFailure(CampusFailure.Kind.Rejected)
        return (result["data"] as? JsonObject) ?: throw CampusFailure(CampusFailure.Kind.Response)
    }

    private suspend fun tasks(session: CampusSession, token: String) =
        api(session, token, "getXspjtask")["pageData"].records()

    private suspend fun courses(session: CampusSession, token: String, task: String) =
        api(session, token, "getXspjStudentCourses", mapOf("taskid" to task))["pageData"].records()

    private fun submitted(course: JsonObject): Boolean = course.string("hassubmit") == "1" || course.string("zt") == "yjs"

    private fun flatten(nodes: List<JsonObject>): List<JsonObject> = nodes.flatMap { node ->
        val children = node["subList"].records()
        if (children.isEmpty()) listOf(node) else flatten(children)
    }

    private fun answers(nodes: List<JsonObject>): Pair<List<JsonObject>, Double> {
        var total = 0.0
        val values = nodes.mapIndexed { index, node ->
            val type = node.string("type")
            val options = node["optionarr"].records()
            val best = options.maxByOrNull { it.string("score").toDoubleOrNull() ?: 0.0 }
            val marked = node.string("isscoredid") == "1" || node.string("isscored") == "是"
            buildJsonObject {
                put("indexid", node["indexid"] ?: JsonPrimitive(""))
                put("index_order", node["ordor"] ?: JsonPrimitive(index + 1))
                put("sfbt", node["isemptyed"] ?: JsonPrimitive("否"))
                put("index_type", type)
                node["firstlevlindex"]?.let { put("yjzb", it) }
                val score = when {
                    type == "打分题" -> (node.string("score").toDoubleOrNull() ?: 0.0) *
                        (node.string("weight").toDoubleOrNull() ?: 1.0)
                    type in setOf("问答题", "填空题", "多选题") -> 0.0
                    else -> best?.string("score")?.toDoubleOrNull() ?: 0.0
                }
                val title = when (type) {
                    "打分题" -> if (score == score.toInt().toDouble()) score.toInt().toString() else score.toString()
                    "多选题" -> options.joinToString("*") { it.string("title") }
                    "问答题", "填空题" -> ""
                    else -> best?.string("title").orEmpty()
                }
                put("index_title", title)
                put("index_score", score)
                if (best != null && type !in setOf("打分题", "问答题", "填空题", "多选题")) {
                    put("option_id", best["id"] ?: JsonPrimitive(0))
                }
                if (marked) total += score
            }
        }
        return values to total
    }
}
