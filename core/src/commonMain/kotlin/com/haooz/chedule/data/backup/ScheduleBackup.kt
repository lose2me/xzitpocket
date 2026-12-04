package com.haooz.chedule.data.backup

import com.haooz.chedule.data.holiday.HolidayManager
import com.haooz.chedule.data.model.TeachingWeekReorganization
import com.haooz.chedule.data.platform.HttpResult
import com.haooz.chedule.data.platform.HttpService
import com.haooz.chedule.data.platform.HttpTimeouts
import com.haooz.chedule.data.platform.NexioLog
import com.haooz.chedule.data.platform.createHttpService
import com.haooz.chedule.data.platform.displayText
import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.data.platform.synchronizedOn
import com.haooz.chedule.data.repo.CourseRepository
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.util.formatCompactStamp
import com.haooz.chedule.data.util.formatDisplayDateTime
import com.haooz.chedule.data.util.jsonToPlainValue
import com.haooz.chedule.data.util.parseCompactStamp
import com.haooz.chedule.data.util.parseJsonElement
import com.haooz.chedule.data.util.parseJsonObject
import com.haooz.chedule.data.util.toJsonElement
import kotlin.concurrent.Volatile
import kotlin.io.encoding.Base64
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import kotlin.time.Clock
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

internal fun <T> withValidatedFullScheduleBackup(
    data: Map<String, Any>,
    legacyScheduleId: String? = null,
    restore: (Map<String, HolidayManager.BackupData>) -> T,
): T {
    validateFullScheduleBackupStructure(data)
    val holidayBackup = HolidayManager.decodeAllSchedulesBackupData(data, legacyScheduleId)
    return restore(holidayBackup)
}

/** 对应 Gson 的 `x?.isJsonPrimitive == true && x.asJsonPrimitive.isString && x.asString.isNotBlank()`。 */
private fun JsonElement?.isNonBlankJsonString(): Boolean =
    this is JsonPrimitive && isString && content.isNotBlank()

/** Export an empty slot for schedules that have never had a course persisted. */
internal fun ensureEmptyScheduleCourseEntries(data: MutableMap<String, Any>, scheduleNames: List<String>) {
    scheduleNames.forEach { name ->
        val key = "schedule_${name}_courses"
        // MutableMap.putIfAbsent 是 JVM 专有，等价展开
        if (!data.containsKey(key)) data[key] = "[]"
    }
}

internal fun shouldPreserveRestoredFolderMembership(data: Map<String, Any>): Boolean =
    data.containsKey("schedule_folders")

internal fun normalizeFullScheduleBackup(data: Map<String, Any>): Map<String, Any> {
    val names = validateFullScheduleBackupStructure(data)
    return if (data.containsKey("schedule_names")) {
        data
    } else {
        data + ("schedule_names" to encodeStringList(names))
    }
}

fun validateFullScheduleBackupStructure(data: Map<String, Any>): List<String> {
    val names = if (data.containsKey("schedule_names")) {
        val rawNames = data["schedule_names"]
        when (rawNames) {
            is String -> runCatching {
                jsonToPlainValue(parseJsonElement(rawNames)) as? List<*>
            }.getOrNull()
            is List<*> -> rawNames
            else -> null
        }
    } else {
        val courseScheduleNames = data.keys.asSequence()
            .filter { it.startsWith("schedule_") && !it.startsWith("schedule_time_config_") && it.endsWith("_courses") }
            .map { it.removePrefix("schedule_").removeSuffix("_courses") }
        val boundScheduleNames = data.keys.asSequence()
            .filter { it.startsWith("schedule_time_config_") }
            .map { it.removePrefix("schedule_time_config_") }
        (courseScheduleNames + boundScheduleNames).distinct().toList()
    } ?: throw IllegalArgumentException("Invalid full schedule backup: malformed schedule names")
    require(names.isNotEmpty() && names.all { it is String && it.isNotBlank() }) {
        "Invalid full schedule backup: schedule names are empty or malformed"
    }
    val scheduleNames = names.filterIsInstance<String>()
    require(scheduleNames.distinct().size == scheduleNames.size) {
        "Invalid full schedule backup: duplicate schedule names"
    }
    require(scheduleNames.all { name ->
        data.containsKey("schedule_${name}_courses") ||
            data.containsKey("schedule_time_config_$name")
    }) { "Invalid full schedule backup: no matching schedule data" }

    if (data.containsKey("schedule_folders")) {
        val rawFolders = data["schedule_folders"] as? String
            ?: throw IllegalArgumentException("Invalid schedule folders in backup")
        // kotlinx 的 JsonElement 用类型判断 + JsonPrimitive.isString 表达与原 Gson 相同的语义。
        val folders = runCatching { parseJsonElement(rawFolders) }.getOrNull()
        require(folders is JsonArray) { "Invalid schedule folder in backup" }
        folders.forEach { folder ->
            require(folder is JsonObject) { "Invalid schedule folder in backup" }
            val id = folder["id"]
            val name = folder["name"]
            val members = folder["schedules"]
            require(
                id.isNonBlankJsonString() &&
                    name.isNonBlankJsonString() &&
                    members is JsonArray && members.all { member ->
                        member is JsonPrimitive && member.isString && member.content in scheduleNames
                    }
            ) { "Invalid schedule folder in backup" }
        }
    }

    scheduleNames.forEach { name ->
        val totalWeeksKey = "schedule_${name}_total_weeks"
        val totalWeeks = if (!data.containsKey(totalWeeksKey)) {
            20
        } else {
            val number = (data[totalWeeksKey] as? Number)?.toDouble()
                ?: throw IllegalArgumentException("Invalid schedule total weeks in backup")
            require(number.isFinite() && number % 1.0 == 0.0 &&
                number in 1.0..CourseRepository.MAX_TOTAL_WEEKS.toDouble()
            ) { "Invalid schedule total weeks in backup" }
            number.toInt()
        }
        val currentWeekKey = "schedule_${name}_current_week"
        if (data.containsKey(currentWeekKey)) {
            val week = (data[currentWeekKey] as? Number)?.toDouble()
                ?: throw IllegalArgumentException("Invalid schedule current week in backup")
            require(
                week.isFinite() && week % 1.0 == 0.0 &&
                    week >= Int.MIN_VALUE.toDouble() && week <= Int.MAX_VALUE.toDouble(),
            ) { "Invalid schedule current week in backup" }
        }
        val classStartKey = "schedule_${name}_class_start_time"
        val classStartDate = if (data.containsKey(classStartKey)) {
            val raw = data[classStartKey] as? String
            CourseRepository.normalizeClassStartDate(raw)
                ?: throw IllegalArgumentException("Invalid schedule semester start date in backup")
        } else null

        val coursesKey = "schedule_${name}_courses"
        if (data.containsKey(coursesKey)) {
            val rawCourses = data[coursesKey] as? String
                ?: throw IllegalArgumentException("Invalid full schedule backup: malformed course data")
            val courses = runCatching {
                jsonToPlainValue(parseJsonElement(rawCourses)) as? List<*>
            }.getOrNull()
            require(courses != null && courses.all { it is Map<*, *> }) {
                "Invalid full schedule backup: malformed course data"
            }
            @Suppress("UNCHECKED_CAST")
            validateSingleScheduleCourseData(
                courses.filterIsInstance<Map<String, Any>>(),
                CourseRepository.MAX_TOTAL_WEEKS,
            )
        }

        val timeConfigBindingKey = "schedule_time_config_$name"
        if (data.containsKey(timeConfigBindingKey)) {
            val binding = (data[timeConfigBindingKey] as? Number)?.toDouble()
            require(
                binding != null && binding.isFinite() && binding % 1.0 == 0.0 &&
                    binding >= 0.0 && binding < Long.MAX_VALUE.toDouble(),
            ) { "Invalid full schedule backup: malformed time configuration binding" }
        }

        val rulesKey = "schedule_${name}_teaching_week_reorganizations"
        if (data.containsKey(rulesKey)) {
            val rawRules = data[rulesKey] as? String
                ?: throw IllegalArgumentException("Invalid teaching-week reorganization backup entry")
            require(classStartDate != null) {
                "Teaching-week reorganization backup requires a valid semester start date"
            }
            TeachingWeekReorganization.decode(rawRules, Int.MAX_VALUE)
        }
    }

    if (data.containsKey("current_schedule_id")) {
        val currentScheduleId = data["current_schedule_id"] as? String
        require(currentScheduleId != null && currentScheduleId in scheduleNames) {
            "Invalid full schedule backup: current schedule id is malformed"
        }
    }

    val knownRuleSuffix = "_teaching_week_reorganizations"
    data.keys.asSequence()
        .filter { it.startsWith("schedule_") && !it.startsWith("schedule_time_config_") && it.endsWith(knownRuleSuffix) }
        .forEach { key ->
            val scheduleName = key.removePrefix("schedule_").removeSuffix(knownRuleSuffix)
            require(scheduleName in scheduleNames) {
                "Invalid full schedule backup: reorganization belongs to an unknown schedule"
            }
        }
    data.keys.asSequence()
        .filter { it.startsWith("schedule_") && !it.startsWith("schedule_time_config_") && it.endsWith("_courses") }
        .forEach { key ->
            val scheduleName = key.removePrefix("schedule_").removeSuffix("_courses")
            require(scheduleName in scheduleNames) {
                "Invalid full schedule backup: course data belongs to an unknown schedule"
            }
        }
    data.keys.asSequence()
        .filter {
            it.startsWith("schedule_") && it != "schedule_names" && it != "schedule_folders" &&
                // schedule_folder_map 是老版本遗留键，需豁免以兼容老用户备份。
                it != "schedule_folder_map" &&
                !it.startsWith("schedule_time_config_")
        }
        .forEach { key ->
            require(scheduleNames.any { key.startsWith("schedule_${it}_") }) {
                "Invalid full schedule backup: setting belongs to an unknown schedule"
            }
        }
    // 时间配置绑定名可能指向已删课表（正常残留），故只校验格式、不要求名字已知。
    data.keys.asSequence()
        .filter { it.startsWith("schedule_time_config_") }
        .map { it.removePrefix("schedule_time_config_") }
        .forEach { scheduleName ->
            require(scheduleName.isNotBlank()) {
                "Invalid full schedule backup: malformed time configuration binding"
            }
        }
    return scheduleNames
}

fun validateSingleScheduleCourseData(
    courses: List<Map<String, Any>>,
    maxWeeks: Int? = null,
) {
    courses.forEach { course ->
        require((course["name"] as? String)?.isNotBlank() == true) {
            "Invalid single-schedule course name"
        }
        fun requiredInteger(key: String): Int {
            val number = (course[key] as? Number)?.toDouble()
                ?: throw IllegalArgumentException("Invalid single-schedule course $key")
            require(number.isFinite() && number % 1.0 == 0.0 &&
                number >= Int.MIN_VALUE.toDouble() && number <= Int.MAX_VALUE.toDouble()
            ) { "Invalid single-schedule course $key" }
            return number.toInt()
        }
        require(requiredInteger("dayOfWeek") in 1..7) {
            "Invalid single-schedule course dayOfWeek"
        }
        val startSection = requiredInteger("startSection")
        val endSection = requiredInteger("endSection")
        require(startSection > 0 && endSection >= startSection) {
            "Invalid single-schedule course section range"
        }
    }
    validateSingleScheduleCourseWeekData(courses, maxWeeks)
}

internal fun validateSingleScheduleCourseWeekData(
    courses: List<Map<String, Any>>,
    maxWeeks: Int? = null,
) {
    require(maxWeeks == null || maxWeeks in 1..CourseRepository.MAX_TOTAL_WEEKS) {
        "Invalid course-week validation horizon"
    }
    courses.forEach { course ->
        if (course.containsKey("selectedWeeks")) {
            val rawWeeks = course["selectedWeeks"] as? List<*>
                ?: throw IllegalArgumentException("Invalid single-schedule selected weeks")
            val weeks = rawWeeks.map { value ->
                val number = (value as? Number)?.toDouble()
                    ?: throw IllegalArgumentException("Invalid single-schedule selected week")
                require(number.isFinite() && number % 1.0 == 0.0 &&
                    number in 1.0..Int.MAX_VALUE.toDouble()
                ) { "Invalid single-schedule selected week" }
                number.toInt()
            }
            require(weeks.distinct().size == weeks.size) {
                "Duplicate single-schedule selected week"
            }
            require(maxWeeks == null || weeks.all { it <= maxWeeks }) {
                "Selected course week exceeds the supported schedule horizon"
            }
        }

        fun exactWeekField(key: String): Int? {
            if (!course.containsKey(key)) return null
            val number = (course[key] as? Number)?.toDouble()
                ?: throw IllegalArgumentException("Invalid single-schedule $key")
            require(number.isFinite() && number % 1.0 == 0.0 &&
                number >= Int.MIN_VALUE.toDouble() && number <= Int.MAX_VALUE.toDouble()
            ) { "Invalid single-schedule $key" }
            return number.toInt()
        }

        val startWeek = exactWeekField("startWeek")
        val endWeek = exactWeekField("endWeek")
        val weekType = exactWeekField("weekType")
        require(startWeek == null || startWeek > 0) { "Invalid single-schedule startWeek" }
        require(endWeek == null || endWeek > 0) { "Invalid single-schedule endWeek" }
        require(maxWeeks == null || startWeek == null || startWeek <= maxWeeks) {
            "Course startWeek exceeds the supported schedule horizon"
        }
        require(maxWeeks == null || endWeek == null || endWeek <= maxWeeks) {
            "Course endWeek exceeds the supported schedule horizon"
        }
        require(startWeek == null || endWeek == null || endWeek >= startWeek) {
            "Invalid single-schedule week range"
        }
        require(weekType == null || weekType in 0..2) { "Invalid single-schedule weekType" }
    }
}
