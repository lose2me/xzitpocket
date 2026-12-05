package com.haooz.chedule.ui.activities.campus

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.CampusCacheKey
import com.haooz.chedule.data.platform.CampusAcademic
import com.haooz.chedule.data.platform.CampusCard
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusFailure
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.data.platform.CampusRecord
import com.haooz.chedule.data.platform.CampusServiceCache
import com.haooz.chedule.data.platform.XzitControlReporting
import com.haooz.chedule.data.platform.campusCardRange
import com.haooz.chedule.data.platform.campusDefaultRange
import com.haooz.chedule.data.platform.currentCampusTerm
import com.haooz.chedule.data.platform.showToast
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.util.todayLocalDate
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.ui.components.DocumentPageScaffold
import com.haooz.chedule.ui.components.scheduleBottomBarHeight
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.chedule.ui.navigation.AppRoute
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.ui.navigation.CampusDestination
import com.haooz.chedule.ui.utils.NativeDocumentAction
import com.haooz.chedule.ui.utils.NativeDocumentActionEffect
import com.haooz.chedule.ui.utils.NativeDocumentSecondaryActionEffect
import com.haooz.nexioui.arrowpreference.ArrowPreference
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.card.PressFeedbackType
import com.haooz.nexioui.icon.NexioIcons
import com.haooz.nexioui.icon.extended.BankCards
import com.haooz.nexioui.icon.extended.Edit
import com.haooz.nexioui.icon.extended.Notes
import com.haooz.nexioui.icon.extended.Link
import com.haooz.nexioui.icon.extended.Settings
import com.haooz.nexioui.icon.extended.Months
import com.haooz.nexioui.icon.extended.File
import com.haooz.nexioui.icon.extended.Home
import com.haooz.nexioui.icon.extended.Messages
import com.haooz.nexioui.icon.extended.ContactsCircle
import com.haooz.nexioui.icon.extended.Refresh
import com.haooz.nexioui.icon.extended.ChevronForward
import com.haooz.nexioui.iconbutton.IconButton
import com.haooz.nexioui.overlaydialog.OverlayDialog
import com.haooz.nexioui.progressindicator.CircularProgressIndicator
import com.haooz.nexioui.switchpreference.SwitchPreference
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.nexioui.topappbar.CollapsibleTopAppBar
import com.haooz.nexioui.topappbar.CollapsibleTopAppBarDefaults
import com.haooz.nexioui.topappbar.SharedScrollBehavior
import com.haooz.nexioui.topappbar.collapsibleTopInset
import com.haooz.nexioui.topappbar.rememberSharedScrollBehavior
import com.haooz.softglass.backdrop.GlassBackdrop
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlin.time.Clock
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalDateTime
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime

internal val CampusPageGutter = 16.dp
internal val CampusCardSpacing = 12.dp

private val serviceEntries = listOf(
    CampusDestination.Academic, CampusDestination.Network, CampusDestination.Repair, CampusDestination.Calendar,
    CampusDestination.Textbooks, CampusDestination.Evaluation,
)

private object ServiceVisibility {
    val options = listOf(CampusDestination.CampusCard, CampusDestination.Power, CampusDestination.Exams) +
        serviceEntries.filterNot { it == CampusDestination.Textbooks }
    val changes = MutableStateFlow<Set<String>?>(null)
    private val store get() = AppStorage.store("campus_services")

    fun hidden(): Set<String> = store.getStringSet("hidden_services", emptySet())

    fun setVisible(destination: CampusDestination, visible: Boolean) {
        val hidden = if (visible) hidden() - destination.name else hidden() + destination.name
        store.edit { putStringSet("hidden_services", hidden) }
        changes.value = hidden
    }
}

@Composable
fun CampusServicesPage(
    modifier: Modifier = Modifier,
    backdrop: GlassBackdrop,
    active: Boolean,
    onOpen: (AppRoute) -> Unit,
) {
    val scroll = rememberSharedScrollBehavior()
    val credentials by CampusAccount.credentials.collectAsState()
    val roomChange by CampusPowerRoom.changes.collectAsState()
    val room = roomChange ?: remember { CampusPowerRoom.saved() }
    val moneyChange by CampusPowerRoom.moneyChanges.collectAsState()
    val showMoney = moneyChange ?: remember { CampusPowerRoom.showMoney() }
    val visibility by ServiceVisibility.changes.collectAsState()
    val hidden = visibility ?: remember { ServiceVisibility.hidden() }
    fun shown(destination: CampusDestination) = destination.name !in hidden
    fun open(destination: CampusDestination) {
        if (credentials == null && destination != CampusDestination.Calendar) {
            showToast(CampusStr.loginRequired())
        } else {
            onOpen(AppRoute.Campus(destination))
        }
    }
    val account = credentials
    val cardRange = account?.let { campusCardRange(it.studentId) }
    val term = currentCampusTerm()
    val powerRange = campusDefaultRange()
    val card = rememberCachedCampusQuery(account, cardRange?.let(CampusServiceCache::card))
    val exams = rememberCachedCampusQuery(account, CampusServiceCache.exams(term))
    val power = rememberCachedCampusQuery(account, CampusServiceCache.power(room, powerRange))
    val exam = exams.value?.let { upcomingCampusExams(it).firstOrNull() }
    var refreshCount by remember { mutableStateOf(0) }
    if (active && account != null && cardRange != null && shown(CampusDestination.CampusCard)) {
        launchCampusQuery(card, refreshToken = refreshCount) {
            CampusCard().query(account, cardRange.first, cardRange.second)
        }
    }
    if (active && account != null && shown(CampusDestination.Exams)) {
        launchCampusQuery(exams, refreshToken = refreshCount) {
            CampusAcademic().exams(account, term, force = refreshCount > 0)
        }
    }
    if (active && account != null && room.isNotBlank() && shown(CampusDestination.Power)) {
        launchCampusQuery(power, refreshToken = refreshCount) {
            loadCampusPowerDirectory().query(room, powerRange.first, powerRange.second)
        }
    }
    Column(modifier) {
        CollapsibleTopAppBar(
            title = CampusStr.services(),
            showSmallTitle = true,
            showLargeTitle = false,
            endAction = { backdropAlpha, shadowAlpha ->
                IconButton(
                    onClick = { refreshCount++ },
                    backdrop = backdrop,
                    icon = NexioIcons.Refresh,
                    contentDescription = CampusStr.refresh(),
                    backdropAlpha = backdropAlpha,
                    shadowAlpha = shadowAlpha,
                )
            },
        )
        LazyColumn(
            modifier = Modifier.widthIn(max = 720.dp).fillMaxSize().align(Alignment.CenterHorizontally)
                .nestedScroll(scroll.nestedScrollConnection),
            contentPadding = PaddingValues(start = CampusPageGutter, top = CampusCardSpacing,
                end = CampusPageGutter, bottom = scheduleBottomBarHeight() + 20.dp),
            verticalArrangement = Arrangement.spacedBy(CampusCardSpacing),
        ) {
            if (shown(CampusDestination.CampusCard) || shown(CampusDestination.Power)) item {
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (shown(CampusDestination.CampusCard)) {
                        CampusServiceCard(
                            CampusDestination.CampusCard,
                            card.value?.card?.value(CampusField.Balance)?.takeIf(String::isNotBlank)
                                ?.let { "$it ${CampusStr.cardCurrency()}" },
                            hint = card.error?.let { CampusStr.cardUnavailable() }, loading = card.loading,
                            modifier = Modifier.weight(1f).fillMaxHeight(),
                            onClick = { open(CampusDestination.CampusCard) },
                        )
                    }
                    if (shown(CampusDestination.Power)) {
                        val amount = power.value?.balance?.let { campusPowerAmount(it, showMoney) }
                        val hint = when {
                            room.isBlank() -> CampusStr.configureRoom()
                            power.error != null -> CampusStr.campusError()
                            else -> null
                        }
                        CampusServiceCard(
                            CampusDestination.Power, amount, hint, power.loading,
                            modifier = Modifier.weight(1f).fillMaxHeight(),
                            onClick = { open(CampusDestination.Power) }.takeIf { account == null || room.isNotBlank() },
                        )
                    }
                }
            }
            if (shown(CampusDestination.Exams)) item {
                CampusServiceCard(
                    CampusDestination.Exams, exam?.title,
                    exam?.value(CampusField.Time)?.takeIf(String::isNotBlank)?.let(::campusExamTimeLabel),
                    exams.loading, Modifier.fillMaxWidth(), onClick = { open(CampusDestination.Exams) },
                )
            }
            item {
                Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                    serviceEntries.filter(::shown).forEach { destination ->
                        ArrowPreference(CampusStr.title(destination), startAction = { CampusIcon(campusServiceIcon(destination)) },
                            onClick = { open(destination) })
                    }
                }
            }
        }
    }
}

@Composable
private fun CampusServiceCard(
    destination: CampusDestination,
    value: String?,
    hint: String? = null,
    loading: Boolean,
    modifier: Modifier,
    onClick: (() -> Unit)?,
) {
    Card(onClick = onClick, modifier = modifier, insideMargin = PaddingValues(16.dp), pressFeedbackType = PressFeedbackType.Sink) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    CampusIcon(campusServiceIcon(destination), Modifier.size(16.dp))
                    CampusSupportingText(CampusStr.title(destination), maxLines = 1)
                }
                if (!value.isNullOrBlank()) Text(value, style = if (destination == CampusDestination.Exams) {
                    NexioTheme.textStyles.title4
                } else NexioTheme.textStyles.title2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (!hint.isNullOrBlank()) CampusSupportingText(hint, maxLines = 2)
            }
            if (loading) CircularProgressIndicator(size = 18.dp)
            else if (onClick != null) Image(NexioIcons.ChevronForward, null, Modifier.size(16.dp),
                colorFilter = ColorFilter.tint(NexioTheme.colorScheme.onSurfaceVariantSummary))
        }
    }
}

private fun campusServiceIcon(destination: CampusDestination) = when (destination) {
    CampusDestination.CampusCard -> NexioIcons.BankCards
    CampusDestination.Power -> NexioIcons.Home
    CampusDestination.Exams -> NexioIcons.Edit
    CampusDestination.Academic -> NexioIcons.Notes
    CampusDestination.Network -> NexioIcons.Link
    CampusDestination.Repair -> NexioIcons.Settings
    CampusDestination.Calendar -> NexioIcons.Months
    CampusDestination.Textbooks -> NexioIcons.File
    CampusDestination.Evaluation -> NexioIcons.Messages
    else -> NexioIcons.ContactsCircle
}

private val examDate = Regex("""(20\d{2})\D(\d{1,2})\D(\d{1,2})(?:\D+(\d{1,2}):(\d{2}))?""")

private fun examStart(time: String): LocalDateTime? {
    val (year, month, day, hour, minute) = examDate.find(time)?.destructured ?: return null
    return runCatching {
        LocalDateTime(year.toInt(), month.toInt(), day.toInt(), hour.toIntOrNull() ?: 23, minute.toIntOrNull() ?: 59)
    }.getOrNull()
}

internal fun upcomingCampusExams(records: List<CampusRecord>): List<CampusRecord> {
    val now = Clock.System.now().toLocalDateTime(TimeZone.currentSystemDefault())
    return records.map { it to examStart(it.value(CampusField.Time)) }
        .filter { (_, start) -> start == null || start >= now }
        .sortedWith(compareBy(nullsLast<LocalDateTime>()) { it.second })
        .map { it.first }
}

internal fun campusExamCountdown(time: String): String? {
    val date = examStart(time)?.date ?: return null
    return when (val days = date.toEpochDays() - todayLocalDate().toEpochDays()) {
        0L -> CampusStr.examToday()
        1L -> CampusStr.examTomorrow()
        in 2L..Long.MAX_VALUE -> CampusStr.examInDays(days.toString())
        else -> null
    }
}

private fun campusExamTimeLabel(time: String): String =
    listOfNotNull(time, campusExamCountdown(time)?.let { "[$it]" }).joinToString(" ")

internal fun CampusRecord.value(field: CampusField): String =
    details.firstOrNull { it.field == field }?.value.orEmpty()

@Composable
private fun CampusServiceSettingsPage(router: AppRouter) {
    val changes by ServiceVisibility.changes.collectAsState()
    val hidden = changes ?: remember { ServiceVisibility.hidden() }
    CampusPage(CampusStr.serviceSettings(), router) {
        item {
            Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                ServiceVisibility.options.forEach { destination ->
                    SwitchPreference(destination.name !in hidden, { ServiceVisibility.setVisible(destination, it) },
                        CampusStr.title(destination), startAction = { CampusIcon(campusServiceIcon(destination)) })
                }
            }
        }
    }
}

@Composable
fun CampusRoute(
    router: AppRouter, route: AppRoute.Campus, pickImage: CampusImagePicker? = null, savePhoto: CampusPhotoSaver? = null,
) {
    val credentials by CampusAccount.credentials.collectAsState()
    val destination = route.destination
    LaunchedEffect(destination, credentials) {
        val screen = when (destination) {
            CampusDestination.CampusCard -> "campus_card"
            CampusDestination.Power -> "power"
            CampusDestination.Exams -> "exams"
            CampusDestination.Academic -> "academic"
            CampusDestination.Network -> "network"
            CampusDestination.Repair -> "repair"
            CampusDestination.Calendar -> "school_calendar"
            CampusDestination.Textbooks -> "textbooks"
            CampusDestination.Evaluation -> "teacher_evaluation"
            else -> null
        }
        if (screen != null) XzitControlReporting.serviceOpened(screen)
    }
    when (destination) {
        CampusDestination.Account -> CampusAccountPage(router)
        CampusDestination.Calendar -> CampusCalendarPage(router)
        CampusDestination.PowerRoom -> CampusPowerRoomPage(router)
        CampusDestination.CampusCardDates, CampusDestination.PowerDates -> CampusDateRangePage(router, route)
        CampusDestination.ServiceSettings -> CampusServiceSettingsPage(router)
        else -> {
            val account = credentials
            if (account == null) {
                CampusPage(CampusStr.title(destination), router) {
                    item {
                        Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                            ArrowPreference(CampusStr.loginRequired(), onClick = {
                                router.navigate(AppRoute.Campus(CampusDestination.Account))
                            })
                        }
                    }
                }
                return
            }
            when (destination) {
                CampusDestination.CampusCard -> CampusCardPage(router, account)
                CampusDestination.Power -> CampusPowerPage(router, account)
                CampusDestination.Exams -> CampusExamsPage(router, account)
                CampusDestination.Academic -> CampusAcademicPage(router, account)
                CampusDestination.Textbooks -> CampusTextbooksPage(router, account)
                CampusDestination.Network -> CampusNetworkPage(router, account)
                CampusDestination.Repair -> CampusRepairPage(router, account)
                CampusDestination.RepairNew -> CampusRepairFormPage(router, account, pickImage)
                CampusDestination.RepairDetail -> CampusRepairDetailPage(router, account, route.argument, savePhoto)
                CampusDestination.CarrierBinding -> CampusCarrierPage(router, account)
                CampusDestination.Evaluation -> CampusEvaluationPage(router, account)
                CampusDestination.Account,
                CampusDestination.Calendar,
                CampusDestination.PowerRoom,
                CampusDestination.CampusCardDates,
                CampusDestination.PowerDates,
                CampusDestination.ServiceSettings -> Unit
            }
        }
    }
}

@Composable
internal fun CampusPage(
    title: String,
    router: AppRouter,
    onRefresh: (() -> Unit)? = null,
    action: CampusHeaderAction? = null,
    body: LazyListScope.() -> Unit,
) {
    CampusDocument(title, router, onRefresh, action) { scroll, _ ->
        CampusPageList(scroll, body = body)
    }
}

internal data class CampusHeaderAction(
    val icon: ImageVector,
    val symbol: String,
    val label: String,
    val onClick: () -> Unit,
)

@Composable
internal fun CampusDocument(
    title: String,
    router: AppRouter,
    onRefresh: (() -> Unit)? = null,
    action: CampusHeaderAction? = null,
    content: @Composable (SharedScrollBehavior, GlassBackdrop) -> Unit,
) {
    val refresh = onRefresh?.let { CampusHeaderAction(NexioIcons.Refresh, "arrow.clockwise", CampusStr.refresh(), it) }
    val native = refresh ?: action
    if (native != null) NativeDocumentActionEffect(NativeDocumentAction(
        symbol = native.symbol, label = native.label, onClick = native.onClick,
    ))
    if (refresh != null && action != null) {
        NativeDocumentSecondaryActionEffect(NativeDocumentAction(
            symbol = action.symbol, label = action.label, onClick = action.onClick,
        ))
    }
    DocumentPageScaffold(
        title = title,
        onBack = { router.popBack() },
        showLargeTitle = false,
        endAction = native?.let {
            { backdropAlpha, shadowAlpha, backdrop ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOfNotNull(action, refresh).forEach { button ->
                        IconButton(
                            onClick = button.onClick, backdrop = backdrop, icon = button.icon,
                            contentDescription = button.label, backdropAlpha = backdropAlpha, shadowAlpha = shadowAlpha,
                        )
                    }
                }
            }
        },
        content = content,
    )
}

@Composable
internal fun CampusPageList(
    scroll: SharedScrollBehavior,
    belowHeader: Boolean = false,
    body: LazyListScope.() -> Unit,
) {
    val topInset = if (belowHeader) Modifier else Modifier.statusBarsPadding()
    Column(Modifier.fillMaxSize().imePadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        LazyColumn(
            modifier = Modifier.widthIn(max = 720.dp).fillMaxSize().then(topInset)
                .collapsibleTopInset(scroll).nestedScroll(scroll.nestedScrollConnection),
            contentPadding = PaddingValues(
                start = CampusPageGutter, end = CampusPageGutter,
                top = CampusCardSpacing + if (belowHeader) 0.dp else CollapsibleTopAppBarDefaults.CollapsedHeight,
                bottom = 40.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(CampusCardSpacing),
            content = body,
        )
    }
}

@Stable
internal class CampusQuery<T>(
    private val scope: CoroutineScope,
    private val account: CampusCredentials? = null,
    private val cache: CampusCacheKey<T>? = null,
) {
    private fun readCache() = if (account != null && cache != null) CampusServiceCache.read(account, cache) else null

    var value by mutableStateOf<T?>(readCache()?.data)
        private set
    var error by mutableStateOf<CampusFailure.Kind?>(null)
        private set
    var loading by mutableStateOf(false)
        private set
    private var job: Job? = null
    private var generation = 0
    private var handledRefresh = 0

    fun load(keepData: Boolean, refreshToken: Int = 0, load: suspend () -> T) {
        val force = handledRefresh != refreshToken
        handledRefresh = refreshToken
        val cached = readCache()
        if (cached != null) {
            value = cached.data
            if (!force && cached.isFresh()) return
        }
        run(keepData || cached != null, load)
    }

    fun run(keepData: Boolean = false, load: suspend () -> T) {
        val request = ++generation
        job?.cancel()
        if (!keepData) value = null
        error = null
        loading = true
        job = scope.launch {
            try {
                val result = load()
                if (request == generation) {
                    value = result
                    if (account != null && cache != null) CampusServiceCache.write(account, cache, result)
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: CampusFailure) {
                if (request == generation) error = failure.kind
            } catch (_: Exception) {
                if (request == generation) error = CampusFailure.Kind.CampusNetwork
            } finally {
                if (request == generation) loading = false
            }
        }
    }
}

@Composable
internal fun <T> rememberCampusQuery(vararg keys: Any?): CampusQuery<T> {
    val scope = rememberCoroutineScope()
    return remember(*keys, scope) { CampusQuery(scope) }
}

@Composable
internal fun <T> rememberCachedCampusQuery(account: CampusCredentials?, cache: CampusCacheKey<T>?): CampusQuery<T> {
    val scope = rememberCoroutineScope()
    return remember(account, cache?.name, scope) { CampusQuery(scope, account, cache) }
}

@Composable
internal fun <T> launchCampusQuery(
    query: CampusQuery<T>,
    vararg keys: Any?,
    keepData: Boolean = false,
    refreshToken: Int = 0,
    load: suspend () -> T,
) {
    val current by rememberUpdatedState(load)
    LaunchedEffect(query, refreshToken, *keys) { query.load(keepData, refreshToken) { current() } }
}

internal fun campusError(kind: CampusFailure.Kind): String = when (kind) {
    CampusFailure.Kind.SignIn -> CampusStr.authError()
    CampusFailure.Kind.Session -> CampusStr.retrySession()
    CampusFailure.Kind.Captcha -> CampusStr.captchaError()
    CampusFailure.Kind.Room -> CampusStr.roomError()
    CampusFailure.Kind.Sms -> CampusStr.resetError()
    CampusFailure.Kind.Password -> CampusStr.invalidPassword()
    CampusFailure.Kind.CampusNetwork -> CampusStr.campusError()
    CampusFailure.Kind.Empty -> CampusStr.empty()
    else -> CampusStr.failed()
}

internal fun LazyListScope.queryStatus(query: CampusQuery<*>) {
    if (query.loading && query.value == null) item { CampusLoading() }
    query.error?.let { failure -> item { CampusNote(campusError(failure)) } }
}

@Composable
internal fun CampusIcon(icon: ImageVector, modifier: Modifier = Modifier.size(22.dp)) {
    Image(icon, contentDescription = null, modifier = modifier,
        colorFilter = ColorFilter.tint(NexioTheme.colorScheme.primary))
}

@Composable
internal fun CampusSupportingText(text: String, modifier: Modifier = Modifier, maxLines: Int = Int.MAX_VALUE) {
    Text(text, modifier, style = NexioTheme.textStyles.body2, color = NexioTheme.colorScheme.onSurfaceVariantSummary,
        maxLines = maxLines, overflow = TextOverflow.Ellipsis)
}

@Composable
internal fun CampusCenteredHint(text: String) {
    Text(text, Modifier.fillMaxWidth(), style = NexioTheme.textStyles.footnote1,
        color = NexioTheme.colorScheme.onSurfaceVariantSummary, textAlign = TextAlign.Center)
}

@Composable
internal fun CampusBadge(text: String, tint: Color = NexioTheme.colorScheme.onSurfaceVariantSummary) {
    Text(text, Modifier.widthIn(max = 168.dp).clip(RoundedCornerShape(8.dp)).background(tint.copy(alpha = 0.12f))
        .padding(horizontal = 8.dp, vertical = 4.dp), style = NexioTheme.textStyles.footnote1,
        color = tint, maxLines = 1, overflow = TextOverflow.Ellipsis)
}

@Composable
internal fun CampusLoading() {
    Row(Modifier.fillMaxWidth().padding(vertical = 16.dp), horizontalArrangement = Arrangement.Center) {
        CircularProgressIndicator(size = 24.dp)
    }
}

@Composable
internal fun CampusEmpty(text: String) {
    Text(text, Modifier.fillMaxWidth().padding(vertical = 24.dp), style = NexioTheme.textStyles.body1,
        color = NexioTheme.colorScheme.onSurfaceVariantSummary, textAlign = TextAlign.Center)
}

internal data class CampusMetric(val label: String, val value: String, val onClick: (() -> Unit)? = null)

@Composable
internal fun CampusMetricGrid(metrics: List<CampusMetric>, prominent: Boolean = false) {
    Column(verticalArrangement = Arrangement.spacedBy(CampusCardSpacing)) {
        metrics.chunked(2).forEach { row ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(CampusCardSpacing)) {
                row.forEach { metric ->
                    Card(onClick = metric.onClick, modifier = Modifier.weight(1f).fillMaxHeight(),
                        insideMargin = PaddingValues(16.dp), pressFeedbackType = PressFeedbackType.Sink) {
                        CampusSupportingText(metric.label)
                        Text(metric.value.ifBlank { "–" }, modifier = Modifier.padding(top = 4.dp),
                            style = if (prominent) NexioTheme.textStyles.title2 else NexioTheme.textStyles.body1)
                    }
                }
                if (row.size == 1) androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
internal fun CampusNote(text: String) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Text(text, color = NexioTheme.colorScheme.onSurfaceVariantSummary)
    }
}

@Composable
internal fun CampusConfirm(show: Boolean, title: String, description: String, dismiss: () -> Unit, confirm: () -> Unit) {
    OverlayDialog(title = title, summary = description, show = show, onDismissRequest = dismiss) {
        androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            FlatTextButton(CampusStr.cancel(), onClick = dismiss, modifier = Modifier.weight(1f))
            FlatTextButton(CampusStr.confirm(), onClick = { dismiss(); confirm() }, modifier = Modifier.weight(1f))
        }
    }
}

internal typealias CampusImagePicker = (((com.haooz.chedule.data.platform.CampusRepairImage?) -> Unit) -> Unit)
