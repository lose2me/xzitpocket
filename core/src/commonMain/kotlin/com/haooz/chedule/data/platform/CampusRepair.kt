package com.haooz.chedule.data.platform

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject

data class CampusRepairChoice(val id: String, val label: String)
data class CampusRepairList(val person: String, val phone: String, val records: List<CampusRecord>)
data class CampusRepairDetails(val record: CampusRecord, val progress: List<CampusRecord>, val imageUrls: List<String>)
data class CampusRepairImage(val bytes: ByteArray, val extension: String, val contentType: String)
data class CampusRepairForm(
    val area: CampusRepairChoice, val item: CampusRepairChoice, val address: String,
    val issue: String, val phone: String, val person: String, val note: String,
    val images: List<CampusRepairImage> = emptyList(),
)
class CampusRepair internal constructor(private val session: CampusSession) {
    private val base = "http://hqgl.xzit.edu.cn/SmartTest"

    companion object {
        suspend fun connect(credentials: CampusCredentials): CampusRepair {
            val session = CampusCas().authenticatedSession(credentials)
            session.get("http://hqgl.xzit.edu.cn/SmartTest/sys/transiturl9002?key=xgcas")
            return CampusRepair(session)
        }
    }

    suspend fun list(): CampusRepairList {
        val (person, phone) = reporter()
        val query = mapOf("page" to "1", "limit" to "50", "areaid" to "", "itemid" to "", "status" to "",
            "btime" to "", "etime" to "", "content" to "")
        return CampusRepairList(person, phone, api("repair/getMyFormList", query)["data"].records().map(::record))
    }

    suspend fun reporter(): Pair<String, String> {
        val user = api("repair/getUserPhone")["map"] as? JsonObject
        return user?.string("username").orEmpty() to user?.string("phone").orEmpty()
    }

    suspend fun areas(parent: String? = null): List<CampusRepairChoice> =
        if (parent == null) choices("repair/getParentArea", mapOf("status" to "0"), "areauuid", "areaname")
        else choices("repair/getAreaListByParent", mapOf("parentid" to parent), "areauuid", "areaname")

    suspend fun items(area: String, parent: String? = null): List<CampusRepairChoice> =
        if (parent == null) choices("repair/getParentItem", mapOf("areaid" to area), "itemuuid", "itemname")
        else choices("repair/getChildItem", mapOf("parentid" to parent), "itemuuid", "itemname")

    private suspend fun choices(path: String, fields: Map<String, String>, id: String, name: String) =
        api(path, fields)["data"].records().mapNotNull { item ->
            item.string(id).takeIf(String::isNotBlank)?.let { CampusRepairChoice(it, item.string(name)) }
        }

    suspend fun detail(id: String): CampusRepairDetails {
        val info = api("repair/getRepairFormById", mapOf("fid" to id))["data"].records().firstOrNull()
            ?: throw CampusFailure(CampusFailure.Kind.Empty)
        val history = campusAttempt { api("process/getbuslog", mapOf("sysid" to id))["data"].records() }.orEmpty()
        val logRows = history.ifEmpty {
            (info["processList"] ?: info["process"] ?: info["flow"] ?: info["nodelist"]).records()
        }
        val photos = buildList {
            listOf("images", "image", "repairimages", "formimages", "imgs", "attachments").forEach { field ->
                info[field]?.toString()?.let(::add)
            }
            logRows.mapNotNullTo(this) { it["imgs"]?.toString() }
        }.flatMap { content ->
            Regex("""https?://[^\s,;"'\]\\]+""").findAll(content).map { it.value }.toList()
        }.distinct()
        val logs = logRows.map { node ->
            fun first(vararg keys: String) = keys.firstNotNullOfOrNull {
                node.string(it).takeIf(String::isNotBlank)
            }.orEmpty()
            CampusRecord(first("nodename", "nodeName", "action", "status"), details(
                CampusField.Time to first("operatetime", "time", "operateTime", "createtime"),
                CampusField.Person to first("operatorname", "operator", "username", "maintainer"),
                CampusField.Note to first("nodecontent", "remark", "comment", "content"),
            ))
        }.filter { it.title.isNotBlank() }
            .sortedByDescending { step -> step.details.firstOrNull { it.field == CampusField.Time }?.value.orEmpty() }
        return CampusRepairDetails(record(info), logs, photos)
    }

    suspend fun submit(request: CampusRepairForm): String {
        val processId = api("process/getProcess", mapOf("systemid" to "AEC93905F80DCC25"))["data"]
            .records().firstOrNull()?.string("uuid")?.takeIf(String::isNotBlank)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val node = api("process/getOneBtn", mapOf("processid" to processId))["data"].records().firstOrNull()
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val visible = node.string("visiblebutton")
        val button = visible.substringBefore('(')
        val code = visible.substringAfter('(', "").substringBefore(')')
        if (button.isBlank() || code.isBlank()) throw CampusFailure(CampusFailure.Kind.Protocol)
        val images = request.images.map { upload(it) }.joinToString(",")
        val inserted = checked("repair/insertForm", mapOf(
            "areauuid" to request.area.id, "itemuuid" to request.item.id, "address" to request.address,
            "content" to request.issue, "phone" to request.phone, "repairer" to request.person,
            "remark" to request.note, "maketime" to "", "images" to images,
        ))
        val id = (inserted["map"] as? JsonObject)?.string("orderid")?.takeIf(String::isNotEmpty)
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val form = api("repair/getRepairFormById", mapOf("fid" to id))["data"].records().firstOrNull()?.toString()
            ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val submitted = checked("process/subprocess", mapOf(
            "btnval" to button, "proobj" to form, "orderid" to id, "bnodecode" to node.string("nodecode"),
            "processid" to processId, "bnodename" to node.string("nodename"), "nodecode" to code, "images" to images,
        ))
        val status = submitted["map"] as? JsonObject
        val observers = if (status?.string("ischange") == "1") {
            val changed = campusAttempt { checked("process/changeprocess", mapOf("busid" to id, "proobj" to form)) }
            (changed?.get("map") as? JsonObject)?.string("visibman").orEmpty().ifBlank { status.string("visibman") }
        } else status?.string("visibman").orEmpty()
        api("repair/updateFormVisibman", mapOf("fid" to id, "visibman" to observers))
        checked("repair/updateFormNode", mapOf("fid" to id, "nodecode" to code, "nodename" to status?.string("nodename").orEmpty()))
        return id
    }

    private suspend fun upload(image: CampusRepairImage): String {
        val auth = api("process/getuploadtoken")
        val token = auth.string("msg").takeIf(String::isNotBlank) ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val url = auth.string("url").takeIf(String::isNotBlank) ?: throw CampusFailure(CampusFailure.Kind.Protocol)
        val boundary = "Campus-" + randomUuidV4()
        val extension = image.extension.takeIf { it in setOf("jpg", "jpeg", "png", "webp") } ?: "jpg"
        val prefix = ("--$boundary\r\nContent-Disposition: form-data; name=\"file\"; filename=\"photo.$extension\"\r\n" +
            "Content-Type: " + image.contentType + "\r\n\r\n").encodeToByteArray()
        val body = prefix + image.bytes + "\r\n--$boundary--\r\n".encodeToByteArray()
        val result = session.upload(withQuery(url, mapOf("token" to token)), body, "multipart/form-data; boundary=$boundary").campusJson()
        if (result.string("code") != "0") throw CampusFailure(CampusFailure.Kind.Rejected)
        return (result["map"] as? JsonObject)?.string("imgurl")?.takeIf(String::isNotBlank)
            ?: throw CampusFailure(CampusFailure.Kind.Response)
    }

    private fun record(row: JsonObject) = CampusRecord(row.string("content"), details(
        CampusField.Order to row.string("orderid"), CampusField.Location to row.string("areaname"),
        CampusField.Category to row.string("itemname"), CampusField.Address to row.string("address"),
        CampusField.Status to row.string("nodename").ifBlank { row.string("status") },
        CampusField.Time to row.string("createtime"), CampusField.Person to row.string("repairer"),
        CampusField.Phone to row.string("phone"), CampusField.Note to row.string("remark"),
    ), row.string("uuid").ifBlank { row.string("formuuid").ifBlank { row.string("orderid") } })

    private suspend fun checked(path: String, form: Map<String, String>): JsonObject = api(path, form).also {
        if (it.string("code") != "0") throw CampusFailure(CampusFailure.Kind.Rejected)
    }

    private suspend fun api(path: String, form: Map<String, String> = emptyMap()): JsonObject {
        val result = session.form("$base/$path", form).campusJson()
        val encoded = result.string("data")
        if (encoded.isNotBlank() && encoded.all { it.isDigit() || it == 'A' }) {
            val decoded = campusAttempt {
                encoded.split('A').filter(String::isNotBlank).map { it.toInt().toChar() }.joinToString("")
            }
            val objectValue = decoded?.let { campusAttempt { Json.parseToJsonElement(it) as? JsonObject } }
            if (objectValue != null) return objectValue
        }
        return result
    }
}
