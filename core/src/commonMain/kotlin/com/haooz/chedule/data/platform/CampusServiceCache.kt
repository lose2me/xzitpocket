package com.haooz.chedule.data.platform

import com.haooz.chedule.data.storage.AppStorage
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlinx.datetime.LocalDate
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull

class CampusCacheKey<T>(
    val name: String,
    internal val encode: (T) -> JsonElement,
    internal val decode: (JsonElement) -> T,
)

object CampusServiceCache {
    data class Entry<T>(val data: T, val savedAt: Long) {
        fun isFresh(now: Long = Clock.System.now().toEpochMilliseconds()): Boolean =
            now - savedAt in 0..5.minutes.inWholeMilliseconds
    }

    private val lock = Any()
    private val store get() = AppStorage.store("campus_service_cache_v1")

    fun <T> read(account: CampusCredentials, key: CampusCacheKey<T>): Entry<T>? = synchronizedOn(lock) {
        if (!AppStorage.isReady || CampusAccount.credentials.value !== account) return@synchronizedOn null
        runCatching {
            val record = Json.parseToJsonElement(store.getString(storageKey(account, key), "")).jsonArray
            val time = requireNotNull(record[0].jsonPrimitive.longOrNull)
            Entry(key.decode(record[1]), time)
        }.getOrNull()
    }

    fun <T> write(account: CampusCredentials, key: CampusCacheKey<T>, value: T) = synchronizedOn(lock) {
        if (!AppStorage.isReady || CampusAccount.credentials.value !== account) return@synchronizedOn
        val now = Clock.System.now().toEpochMilliseconds()
        val slot = storageKey(account, key)
        runCatching {
            val payload = JsonArray(listOf(JsonPrimitive(now), key.encode(value))).toString()
            if (payload.length > 1_000_000) return@runCatching
            val oldest = store.all().entries.filter { it.key != slot }
                .sortedByDescending { (_, value) -> (value as? String)?.drop(1)?.substringBefore(',')?.toLongOrNull() ?: 0 }
                .drop(23)
            store.edit {
                oldest.forEach { remove(it.key) }
                putString(slot, payload)
            }
        }
        Unit
    }

    internal fun clear(account: CampusCredentials) = synchronizedOn(lock) {
        if (AppStorage.isReady) runCatching {
            val keys = store.all().keys.filter { it.startsWith(account.studentId + "/") }
            store.edit { keys.forEach { remove(it) } }
        }
        Unit
    }

    fun invalidate(account: CampusCredentials, key: CampusCacheKey<*>) = synchronizedOn(lock) {
        if (AppStorage.isReady && CampusAccount.credentials.value === account) {
            runCatching { store.remove(storageKey(account, key)) }
        }
        Unit
    }

    private fun storageKey(account: CampusCredentials, key: CampusCacheKey<*>) =
        "${account.studentId}/${key.name}"

    fun card(range: Pair<LocalDate, LocalDate>) = CampusCacheKey(
        "card/${range.first}/${range.second}",
        { result: CampusCardResult -> row(result.card.json(), result.transactions.json(::recordJson), result.historyAvailable) },
        { value -> value.jsonArray.let { CampusCardResult(readRecord(it[0]), it[1].list(::readRecord), it[2].flag()) } },
    )

    fun power(room: String, range: Pair<LocalDate, LocalDate>) = CampusCacheKey(
        "power/$room/${range.first}/${range.second}",
        { result: CampusPowerResult ->
            row(result.room, result.balance, result.totalUsage, result.estimate,
                result.readings.json { row(it.date.toString(), it.amount) })
        },
        { value -> value.jsonArray.let {
            CampusPowerResult(it[0].str(), it[1].str(), it[2].str(), it[3].jsonPrimitive.intOrNull,
                it[4].list { row -> row.jsonArray.let { CampusPowerUsage(LocalDate.parse(it[0].str()), it[1].str()) } })
        } },
    )

    fun exams(term: CampusTerm) = recordList("exams/${term.year}/${term.term}")
    fun textbooks(term: CampusTerm) = recordList("textbooks/${term.year}/${term.term}")

    val textbookTerms = CampusCacheKey(
        "textbook_terms",
        { terms: List<CampusTerm> -> terms.json { row(it.year, it.term) } },
        { value -> value.list { it.jsonArray.let { CampusTerm(it[0].jsonPrimitive.int, it[1].jsonPrimitive.int) } } },
    )

    val network = CampusCacheKey(
        "network",
        { data: CampusNetworkData ->
            row(data.account.json(), data.devices.json { row(it.mac, it.kind, it.lastTime, it.ip, it.online) }, data.devicesAvailable)
        },
        { value -> value.jsonArray.let {
            CampusNetworkData(readRecord(it[0]), it[1].list { device ->
                device.jsonArray.let { CampusDevice(it[0].str(), it[1].str(), it[2].str(), it[3].str(), it[4].flag()) }
            }, it[2].flag())
        } },
    )

    val repair = CampusCacheKey(
        "repair",
        { list: CampusRepairList -> row(list.person, list.phone, list.records.json(::recordJson)) },
        { value -> value.jsonArray.let { CampusRepairList(it[0].str(), it[1].str(), it[2].list(::readRecord)) } },
    )

    fun repairDetail(id: String) = CampusCacheKey(
        "repair_detail/$id",
        { detail: CampusRepairDetails ->
            row(detail.record.json(), detail.progress.json(::recordJson), detail.imageUrls.json(::JsonPrimitive))
        },
        { value -> value.jsonArray.let { CampusRepairDetails(readRecord(it[0]), it[1].list(::readRecord), it[2].list { it.str() }) } },
    )

    val evaluation = CampusCacheKey(
        "evaluation",
        { tasks: List<CampusEvaluationTask> ->
            tasks.json { task ->
                row(task.title, task.open, task.start, task.end, task.courses.json { row(it.title, it.teacher, it.submitted) })
            }
        },
        { value -> value.list { task ->
            task.jsonArray.let {
                CampusEvaluationTask(it[0].str(), it[1].flag(), it[2].str(), it[3].str(), it[4].list { course ->
                    course.jsonArray.let { CampusEvaluationCourse(it[0].str(), it[1].str(), it[2].flag()) }
                })
            }
        } },
    )

    val academic = CampusCacheKey(
        "academic",
        { data: CampusAcademicResult ->
            row(data.summary?.json(), data.grades.json(::recordJson), data.requirements.json(::requirementJson))
        },
        { value -> value.jsonArray.let {
            CampusAcademicResult((it[0] as? JsonObject)?.let(::readRecord), it[1].list(::readRecord), it[2].list(::readRequirement))
        } },
    )

    private fun recordList(name: String) =
        CampusCacheKey(name, { list: List<CampusRecord> -> list.json(::recordJson) }, { it.list(::readRecord) })

    private fun requirementJson(requirement: CampusRequirement): JsonArray =
        row(requirement.record.json(), requirement.children.json(::requirementJson),
            requirement.courseSource?.let { row(it.nodeId, it.studentKey, it.elective) })

    private fun readRequirement(value: JsonElement): CampusRequirement = value.jsonArray.let {
        CampusRequirement(readRecord(it[0]), it[1].list(::readRequirement), (it[2] as? JsonArray)?.let { source ->
            CampusRequirementSource(source[0].str(), source[1].str(), source[2].flag())
        })
    }

    private fun CampusRecord.json() = recordJson(this)

    private fun recordJson(record: CampusRecord): JsonObject = JsonObject(mapOf(
        "title" to JsonPrimitive(record.title),
        "id" to JsonPrimitive(record.id),
        "details" to record.details.json { row(it.field.name, it.value) },
    ))

    private fun readRecord(value: JsonElement): CampusRecord = value.jsonObject.let { record ->
        CampusRecord(record.getValue("title").str(), record.getValue("details").list { detail ->
            detail.jsonArray.let { CampusDetail(CampusField.valueOf(it[0].str()), it[1].str()) }
        }, record.getValue("id").str())
    }

    private fun row(vararg fields: Any?): JsonArray = JsonArray(fields.map { field ->
        when (field) {
            null -> kotlinx.serialization.json.JsonNull
            is Boolean -> JsonPrimitive(field)
            is Number -> JsonPrimitive(field)
            is JsonElement -> field
            is String -> JsonPrimitive(field)
            else -> error("Unsupported cache field")
        }
    })

    private fun <T> List<T>.json(encode: (T) -> JsonElement) = JsonArray(map(encode))
    private fun <T> JsonElement.list(decode: (JsonElement) -> T) = jsonArray.map(decode)
    private fun JsonElement.str() = jsonPrimitive.content
    private fun JsonElement.flag() = jsonPrimitive.boolean
}
