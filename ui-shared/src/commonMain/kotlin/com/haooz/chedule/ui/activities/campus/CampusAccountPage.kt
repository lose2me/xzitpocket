package com.haooz.chedule.ui.activities.campus

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.model.Course
import com.haooz.chedule.data.model.TimeConfig
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.CampusAcademic
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusFailure
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.data.platform.CampusPasswordReset
import com.haooz.chedule.data.platform.CampusResetChallenge
import com.haooz.chedule.data.platform.CampusSchedule
import com.haooz.chedule.data.platform.CampusSchoolCalendar
import com.haooz.chedule.data.platform.CampusTerm
import com.haooz.chedule.data.platform.SchoolRoutine
import com.haooz.chedule.data.platform.currentCampusTerm
import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.data.repo.CourseRepository
import com.haooz.chedule.data.util.todayLocalDate
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.ui.components.SettingInputRow
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.viewmodel.scheduleViewModel
import com.haooz.chedule.viewmodel.settingsViewModel
import com.haooz.nexioui.arrowpreference.ArrowPreference
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.divider.HorizontalDivider
import com.haooz.nexioui.overlaydialog.OverlayDialog
import com.haooz.nexioui.textfield.FormTextField
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.withContext
import kotlinx.datetime.LocalDate

@Composable
internal fun CampusAccountPage(router: AppRouter) {
    val current by CampusAccount.credentials.collectAsState()
    var studentId by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var resetting by remember { mutableStateOf(false) }
    var logout by remember { mutableStateOf(false) }
    var chooseTerm by remember { mutableStateOf(false) }
    val login = rememberCampusQuery<Unit>()
    val timetable = rememberCampusQuery<String>(current)
    val repository = remember { CourseRepository.getInstance() }
    val scheduleViewModel = scheduleViewModel()
    val settingsViewModel = settingsViewModel()
    val termDate = campusTermDate(repository)
    var term by remember { mutableStateOf(currentCampusTerm(termDate)) }

    CampusPage(CampusStr.campusLogin(), router) {
        val account = current
        if (account == null) {
            item {
                CampusSignInFields(studentId, { studentId = it }, password, { password = it }, enabled = !login.loading)
            }
            item {
                FlatTextButton(
                    text = CampusStr.login(),
                    enabled = !login.loading && studentId.isNotBlank() && password.isNotEmpty(),
                    onClick = { login.run { CampusAccount.signIn(studentId, password); password = "" } },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            item {
                Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                    ArrowPreference(CampusStr.passwordReset(), onClick = { resetting = true }, enabled = !login.loading)
                }
            }
            queryStatus(login)
        } else {
            item {
                Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                    ArrowPreference(CampusStr.username(), summary = account.studentId)
                    ArrowPreference(CampusStr.terms(), summary = campusTermLabel(term), onClick = { chooseTerm = true })
                    ArrowPreference(CampusStr.syncSchedule(), summary = CampusStr.syncNotice(), enabled = !timetable.loading,
                        onClick = {
                            timetable.run {
                                val data = CampusAcademic().timetable(account, term)
                                val calendar = try {
                                    CampusSchoolCalendar.load()
                                } catch (failure: CancellationException) {
                                    throw failure
                                } catch (_: Exception) {
                                    emptyList()
                                }
                                val publishedStart = calendar.firstOrNull()?.date
                                    ?.takeIf { currentCampusTerm(it) == term }
                                val start = publishedStart ?: termDate.takeIf { currentCampusTerm(it) == term }
                                val weeks = publishedStart?.let {
                                    (calendar.last().date.toEpochDays() - it.toEpochDays()).toInt() / 7 + 1
                                }
                                withContext(ioDispatcher) {
                                    val routine = publishedStart?.let { CampusSchoolCalendar.publishedRoutine() }
                                    val name = saveCampusSchedule(repository, data, campusTermLabel(term), start, weeks, routine)
                                    if (publishedStart != null) CampusSchoolCalendar.apply(name, calendar)
                                    scheduleViewModel.refreshScheduleList()
                                    if (name == repository.getCurrentScheduleId()) settingsViewModel.refreshSettings()
                                    name
                                }
                            }
                        })
                    ArrowPreference(CampusStr.logout(), onClick = { logout = true }, enabled = !timetable.loading)
                }
            }
            queryStatus(timetable)
            timetable.value?.let { result -> item { CampusNote(result) } }
        }
    }
    if (resetting) CampusPasswordPanel { resetting = false }
    CampusTermDialog(chooseTerm, campusTermOptions(term), { chooseTerm = false }) { term = it }
    CampusConfirm(logout, CampusStr.logout(), CampusStr.logoutPrompt(), { logout = false }) {
        CampusAccount.signOut()
        studentId = ""
        password = ""
    }
}

@Composable
internal fun CampusSignInFields(
    studentId: String,
    onStudentIdChange: (String) -> Unit,
    password: String,
    onPasswordChange: (String) -> Unit,
    enabled: Boolean,
) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
        SettingInputRow(CampusStr.username(), studentId, { onStudentIdChange(it.trim()) }, enabled = enabled)
        HorizontalDivider(Modifier.padding(horizontal = 16.dp))
        SettingInputRow(CampusStr.password(), password, onPasswordChange, enabled = enabled, masked = true)
    }
}

private fun saveCampusSchedule(
    repository: CourseRepository,
    timetable: CampusSchedule,
    label: String,
    date: LocalDate?,
    publishedWeeks: Int?,
    routine: SchoolRoutine?,
): String {
    if (timetable.courses.isEmpty()) throw CampusFailure(CampusFailure.Kind.Empty)
    val existing = repository.getScheduleNames().toSet()
    fun List<Course>.forComparison(): List<Course> =
        map { it.copy(scheduleId = "", lastModified = 0) }.sortedBy(Course::id)
    val imported = timetable.courses.forComparison()
    val matching = existing.firstOrNull { name ->
        (name == label || name.startsWith("$label (")) &&
            repository.getCoursesForSchedule(name).forComparison() == imported
    }
    if (matching != null) {
        val config = repository.getTimeConfig(repository.getScheduleTimeConfigId(matching))
        if (routine != null && config.isDefaultCampusImportRoutine()) {
            repository.applySchoolRoutine(matching, routine)
        }
        return matching
    }
    val name = generateSequence(1) { it + 1 }.map { if (it == 1) label else "$label ($it)" }.first { it !in existing }
    repository.addSchedule(name)
    try {
        repository.createDefaultTimeConfigForSchedule(name)
        if (routine != null) repository.applySchoolRoutine(name, routine)
        if (date != null) repository.setClassStartTime(name, date.toString())
        if (publishedWeeks != null) {
            repository.setTotalWeeks(name, maxOf(publishedWeeks, timetable.courses.maxOf { it.endWeek }))
        }
        repository.saveCoursesForSchedule(name, timetable.courses)
    } catch (failure: Exception) {
        repository.deleteSchedule(name)
        throw failure
    }
    return name
}

private fun CourseRepository.applySchoolRoutine(scheduleId: String, routine: SchoolRoutine) {
    applyTimeImportToSchedule(scheduleId, routine.morning.size, routine.afternoon.size, routine.evening.size,
        routine.morning, routine.afternoon, routine.evening)
}

private fun TimeConfig.isDefaultCampusImportRoutine(): Boolean {
    val base = TimeConfig(id = id, name = name)
    val generatedTimes = buildMap {
        Course.defaultMorningTimes.forEach { (i, time) -> put("morning_$i", time) }
        Course.defaultAfternoonTimes.forEach { (i, time) -> put("afternoon_$i", time) }
        Course.defaultEveningTimes.forEach { (i, time) -> put("evening_$i", time) }
    }
    return this == base.ensureRoutine() || this == base.copy(sectionTimes = generatedTimes).ensureRoutine()
}

internal fun campusTermDate(repository: CourseRepository): LocalDate =
    runCatching { LocalDate.parse(repository.getClassStartTime()) }.getOrElse { todayLocalDate() }

@Composable
private fun CampusPasswordPanel(dismiss: () -> Unit) {
    OverlayDialog(show = true, title = CampusStr.passwordReset(), onDismissRequest = dismiss) {
        CampusPasswordForm(
            modifier = Modifier.heightIn(max = 480.dp).verticalScroll(rememberScrollState()),
            onDone = dismiss,
        )
    }
}

@Stable
internal class CampusPasswordRecoveryState(
    private val reset: CampusPasswordReset,
    private val sent: CampusQuery<Unit>,
    private val verified: CampusQuery<CampusResetChallenge>,
    private val completed: CampusQuery<Unit>,
) {
    var phone by mutableStateOf("")
    var code by mutableStateOf("")
    var account by mutableStateOf("")
    var password by mutableStateOf("")

    val challenge get() = verified.value
    val smsSent get() = sent.value != null
    val isComplete get() = completed.value != null
    val loading get() = sent.loading || verified.loading || completed.loading
    val error get() = completed.error ?: verified.error ?: sent.error
    val canSendSms get() = phone.length == 11 && !loading
    val canVerify get() = smsSent && code.isNotBlank() && !loading
    val canReset get() = challenge != null && account.isNotBlank() && password.isNotBlank() && !loading

    fun sendSms() {
        if (!canSendSms) return
        sent.run(keepData = true) { reset.sendCode(phone) }
    }

    fun verifySms() {
        if (!canVerify) return
        verified.run { reset.verifyCode(phone, code).also { account = it.accounts.first().studentId } }
    }

    fun resetPassword() {
        val token = challenge?.token ?: return
        if (!canReset) return
        completed.run {
            reset.resetPassword(phone, account, token, password)
            password = ""
        }
    }
}

@Composable
internal fun rememberCampusPasswordRecoveryState(): CampusPasswordRecoveryState {
    val sent = rememberCampusQuery<Unit>()
    val verified = rememberCampusQuery<CampusResetChallenge>()
    val completed = rememberCampusQuery<Unit>()
    return remember(sent, verified, completed) {
        CampusPasswordRecoveryState(CampusPasswordReset(), sent, verified, completed)
    }
}

@Composable
private fun CampusPasswordForm(
    modifier: Modifier = Modifier,
    onDone: () -> Unit,
) {
    val recovery = rememberCampusPasswordRecoveryState()

    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when {
            recovery.isComplete -> {
                CampusNote(CampusStr.completed())
                FlatTextButton(CampusStr.confirm(), onClick = onDone, modifier = Modifier.fillMaxWidth())
            }
            recovery.challenge == null -> {
                val phoneLabel = CampusStr.field(CampusField.Phone)
                FormTextField(
                    value = recovery.phone,
                    onValueChange = { recovery.phone = it.filter(Char::isDigit).take(11) },
                    label = phoneLabel,
                    placeholder = phoneLabel,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                    modifier = Modifier.fillMaxWidth(),
                    enabled = !recovery.smsSent && !recovery.loading,
                )
                if (recovery.smsSent) {
                    val codeLabel = CampusStr.sms()
                    FormTextField(
                        value = recovery.code,
                        onValueChange = { recovery.code = it.filter(Char::isDigit).take(12) },
                        label = codeLabel,
                        placeholder = codeLabel,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth(),
                        enabled = !recovery.loading,
                    )
                    FlatTextButton(
                        CampusStr.verifySms(),
                        enabled = recovery.canVerify,
                        onClick = recovery::verifySms,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                FlatTextButton(
                    CampusStr.sendSms(),
                    enabled = recovery.canSendSms,
                    onClick = recovery::sendSms,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            else -> {
                CampusNewPasswordFields(recovery, enabled = !recovery.loading)
                FlatTextButton(
                    CampusStr.confirm(),
                    enabled = recovery.canReset,
                    onClick = recovery::resetPassword,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
        recovery.error?.let { CampusNote(campusError(it)) }
    }
}

@Composable
internal fun CampusNewPasswordFields(recovery: CampusPasswordRecoveryState, enabled: Boolean) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        recovery.challenge?.accounts?.forEach { option ->
            ArrowPreference(
                option.studentId,
                summary = option.label,
                enabled = enabled,
                endActions = {
                    if (recovery.account == option.studentId) {
                        com.haooz.chedule.ui.components.text.material.Text(CampusStr.confirm())
                    }
                },
                onClick = { recovery.account = option.studentId },
            )
        }
        val passwordLabel = CampusStr.newPassword()
        FormTextField(
            value = recovery.password,
            onValueChange = {
                if (it.length <= 4096 && '\n' !in it && '\r' !in it) recovery.password = it
            },
            label = passwordLabel,
            placeholder = passwordLabel,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
            modifier = Modifier.fillMaxWidth(),
            enabled = enabled,
            visualTransformation = PasswordVisualTransformation(),
        )
    }
}

internal fun campusTermOptions(selected: CampusTerm): List<CampusTerm> =
    ((selected.year + 1) downTo (selected.year - 5)).flatMap { listOf(CampusTerm(it, 2), CampusTerm(it, 1)) }

internal fun campusTermLabel(term: CampusTerm): String =
    term.year.toString() + "–" + (term.year + 1) + " · " + if (term.term == 1) CampusStr.firstTerm() else CampusStr.secondTerm()

@Composable
internal fun CampusTermDialog(show: Boolean, options: List<CampusTerm>, dismiss: () -> Unit, select: (CampusTerm) -> Unit) {
    OverlayDialog(show = show, title = CampusStr.terms(), onDismissRequest = dismiss) {
        Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState())) {
            options.forEach { term -> ArrowPreference(campusTermLabel(term), onClick = { select(term); dismiss() }) }
        }
    }
}
