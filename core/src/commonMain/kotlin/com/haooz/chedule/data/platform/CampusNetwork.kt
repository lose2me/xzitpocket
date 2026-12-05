package com.haooz.chedule.data.platform

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

data class CampusNetworkData(val account: CampusRecord, val devices: List<CampusDevice>, val devicesAvailable: Boolean)
data class CampusDevice(val mac: String, val kind: String, val lastTime: String, val ip: String, val online: Boolean)
enum class CampusCarrier { Telecom, Mobile, Unicom }

class CampusNetwork {
    private val base = "http://211.87.126.147:8080/Self"
    private val ajax = mapOf("X-Requested-With" to "XMLHttpRequest", "Accept" to "application/json, text/javascript, */*")

    suspend fun query(credentials: CampusCredentials): CampusNetworkData {
        val session = login(credentials)
        val address = "$base/service/myMac"
        val direct = campusAttempt { session.get(address, ajax).campusJson() }
        val user = if (direct?.containsKey("userName") == true || direct?.containsKey("userRealName") == true) {
            direct
        } else {
            val html = session.get(address).text
            val embedded = Regex("""\}\)\((\{.*?\})\);""", RegexOption.DOT_MATCHES_ALL).findAll(html)
                .mapNotNull { campusAttempt { Json.parseToJsonElement(it.groupValues[1]) as? JsonObject } }
                .firstOrNull { it.containsKey("userName") || it.containsKey("userRealName") }
            embedded ?: throw CampusFailure(CampusFailure.Kind.Response)
        }
        val deviceResponse = campusAttempt { session.get("$base/service/getMacList").campusJson() }
        val rawDevices = deviceResponse?.get("rows") as? JsonArray
        val devices = rawDevices.orEmpty().mapNotNull { element ->
            val row = element as? JsonArray ?: return@mapNotNull null
            if (row.size < 5) return@mapNotNull null
            fun text(index: Int) = (row[index] as? JsonPrimitive)?.content.orEmpty()
            CampusDevice(text(1), text(2), text(3), text(4), text(0) == "1")
        }
        fun quantity(key: String, divisor: Int, unit: String): String {
            val value = user.string(key).toDoubleOrNull()?.takeIf(Double::isFinite) ?: return ""
            return ((value / divisor * 100).toLong() / 100.0).toString() + " " + unit
        }
        return CampusNetworkData(
            CampusRecord(user.string("userRealName"), details(
                CampusField.Account to user.string("userName"), CampusField.Class to user.string("memo"),
                CampusField.Type to (user["serviceDefault"] as? JsonObject)?.string("defaultName").orEmpty(),
                CampusField.Time to quantity("useTime", 60, "h"),
                CampusField.Traffic to quantity("useFlow", 1024, "GB"),
                CampusField.Download to quantity("internetDownFlow", 1024, "GB"),
                CampusField.Upload to quantity("internetUpFlow", 1024, "GB"),
                CampusField.Device to (user["userGroup"] as? JsonObject)?.string("ipMaxCount").orEmpty(),
                CampusField.Status to user.string("useFlag"),
            )), devices, deviceResponse != null,
        )
    }

    suspend fun unbind(credentials: CampusCredentials, mac: String) {
        val number = mac.replace("-", "").replace(":", "").uppercase()
        if (!Regex("[0-9A-F]{12}").matches(number)) throw CampusFailure(CampusFailure.Kind.Rejected)
        val session = login(credentials)
        val address = "$base/service/myMac"
        val csrf = Regex("""ajaxCsrfToken.*?["']([a-fA-F0-9-]{36})["']""")
            .find(session.get(address).text)?.groupValues?.get(1)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val url = withQuery("$base/service/unbindmac", mapOf("mac" to number, "ajaxCsrfToken" to csrf))
        acceptAction(session.get(url, ajax + ("Referer" to address)))
    }

    suspend fun bind(credentials: CampusCredentials, carrier: CampusCarrier, account: String, password: String) {
        val session = login(credentials)
        val address = "$base/service/operatorId"
        val inputs = namedInputs(session.get(address).text)
        val token = inputs["csrftoken"] ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val field = when (carrier) {
            CampusCarrier.Mobile -> 1
            CampusCarrier.Unicom -> 3
            CampusCarrier.Telecom -> 5
        }
        val fields = (1..6).associate { "FLDEXTRA$it" to inputs["FLDEXTRA$it"].orEmpty() } +
            mapOf("csrftoken" to token, "FLDEXTRA$field" to account, "FLDEXTRA"+(field+1) to password)
        acceptAction(session.form("$base/service/bind-operator", fields, ajax + ("Referer" to address)))
    }

    private suspend fun login(credentials: CampusCredentials): CampusSession {
        val session = CampusSession()
        val html = session.get("$base/login")
        if (!html.isSuccessful) throw CampusFailure(CampusFailure.Kind.CampusNetwork)
        val code = namedInputs(html.text)["checkcode"] ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        session.get("$base/login/randomCode?t=0.1")
        val result = session.form("$base/login/verify", mapOf(
            "account" to credentials.studentId, "password" to credentials.password, "checkcode" to code,
            "foo" to "", "bar" to "",
        ), mapOf("Referer" to "$base/login/"), follow = false)
        if (result.code != 302 || result.header("Location")?.contains("dashboard") != true) {
            throw CampusFailure(CampusFailure.Kind.SignIn)
        }
        return session
    }

    private fun acceptAction(result: HttpResult) {
        if (!result.isSuccessful) throw CampusFailure(CampusFailure.Kind.Server, result.code)
        val json = campusAttempt { result.campusJson() }
        val msg = json?.string("message").orEmpty().ifBlank { json?.string("msg").orEmpty() }
            .ifBlank { Regex("""\}\)\('([^']+)'\)""").findAll(result.text).lastOrNull()?.groupValues?.get(1).orEmpty() }
        val okay = json?.string("success") == "true" || json?.string("code") in setOf("0", "200") ||
            msg.contains("成功") || msg.equals("success", true)
        if (!okay || msg.contains("失败")) throw CampusFailure(CampusFailure.Kind.Rejected)
    }
}

internal fun namedInputs(html: String): Map<String, String> =
    Regex("""<input\b[^>]*>""", RegexOption.IGNORE_CASE).findAll(html).map { htmlAttributes(it.value) }
        .mapNotNull { attrs -> (attrs["name"] ?: attrs["id"])?.let { it to attrs["value"].orEmpty() } }
        .toMap()
