package com.haooz.chedule.ui.activities.campus

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.CampusCard
import com.haooz.chedule.data.platform.CampusCardResult
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusFailure
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.data.platform.CampusPower
import com.haooz.chedule.data.platform.CampusPowerResult
import com.haooz.chedule.data.platform.CampusPowerUsage
import com.haooz.chedule.data.platform.CampusRecord
import com.haooz.chedule.data.platform.CampusServiceCache
import com.haooz.chedule.data.platform.campusCardRange
import com.haooz.chedule.data.platform.campusDefaultRange
import com.haooz.chedule.data.platform.showToast
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.storage.getStringOrNull
import com.haooz.chedule.data.util.todayLocalDate
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.ui.activities.holidayCalendarStrings
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.chedule.ui.navigation.AppRoute
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.ui.navigation.CampusDestination
import com.haooz.chedule.uishared.resources.Res
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.textfield.TextField
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.nexioui.topappbar.CollapsibleTopAppBarDefaults
import kotlin.math.abs
import kotlin.math.roundToLong
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.isoDayNumber
import kotlinx.datetime.minus
import kotlinx.datetime.number
import kotlinx.datetime.plus
import org.jetbrains.compose.resources.ExperimentalResourceApi

@Composable
internal fun CampusCardPage(router: AppRouter, credentials: CampusCredentials) {
    val card = remember { CampusCard() }
    val fullRange = remember(credentials) { campusCardRange(credentials.studentId) }
    var range by remember(credentials) { mutableStateOf(fullRange) }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.card(range))
    var cardInfo by remember(credentials, fullRange) {
        mutableStateOf(CampusServiceCache.read(credentials, CampusServiceCache.card(fullRange))?.data?.card)
    }
    val load: suspend () -> CampusCardResult = {
        val selected = range
        val result = card.query(credentials, selected.first, selected.second)
        val cached = query.value
        if (!result.historyAvailable && cached?.historyAvailable == true) {
            throw CampusFailure(CampusFailure.Kind.CampusNetwork)
        }
        result
    }
    ReceiveCampusRange(CampusDestination.CampusCardDates) { range = it }
    launchCampusQuery(query, load = load)
    LaunchedEffect(query.value) {
        if (range == fullRange || cardInfo == null) cardInfo = query.value?.card ?: cardInfo
    }
    CampusPage(CampusStr.card(), router, onRefresh = { query.run(keepData = true, load = load) }) {
        val info = cardInfo ?: query.value?.card
        if (info == null) {
            if (query.error == CampusFailure.Kind.Empty) {
                item { CampusNote(CampusStr.cardUnavailable()) }
            } else {
                queryStatus(query)
            }
            return@CampusPage
        }
        val balance = info.value(CampusField.Balance)
        val currency = CampusStr.cardCurrency()
        item { Text(CampusStr.cardInformation(), style = NexioTheme.textStyles.title3) }
        item {
            CampusMetricGrid(listOf(
                CampusMetric(CampusStr.field(CampusField.CardNumber), info.value(CampusField.CardNumber)),
                CampusMetric(CampusStr.field(CampusField.Balance), "$balance $currency"),
            ))
        }
        item {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween) {
                Text(CampusStr.history(), style = NexioTheme.textStyles.title4)
                val pending = info.value(CampusField.PendingBalance)
                CampusSupportingText(CampusStr.field(CampusField.PendingBalance) + " " +
                    (pending.toDoubleOrNull()?.let { campusDecimal(it) + " " + currency } ?: "–"))
            }
        }
        item { CampusDateField(range, !query.loading) { router.openCampusRange(CampusDestination.CampusCardDates, range, fullRange.first) } }
        queryStatus(query)
        query.value?.let { result ->
            if (!result.historyAvailable) item { CampusEmpty(CampusStr.historyUnavailable()) }
            else if (result.transactions.isEmpty()) item { CampusEmpty(CampusStr.noTransactions()) }
            else items(result.transactions.size) { i ->
                CampusTransaction(result.transactions[i], balance.takeIf { i == 0 })
            }
        }
    }
}

@Composable
private fun CampusTransaction(record: CampusRecord, balance: String?) {
    val amount = record.value(CampusField.Amount)
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(record.title.ifBlank { record.value(CampusField.Type) }, style = NexioTheme.textStyles.title4,
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                CampusSupportingText(record.value(CampusField.Time))
            }
            Column(horizontalAlignment = Alignment.End) {
                if (amount.isNotBlank()) Text(
                    if (amount.startsWith('-') || amount.startsWith('+')) amount else "+$amount",
                    style = NexioTheme.textStyles.body1,
                    color = if (amount.startsWith('-')) NexioTheme.colorScheme.error else NexioTheme.colorScheme.primary,
                )
                if (!balance.isNullOrBlank()) CampusSupportingText(CampusStr.remainingBalance(balance))
            }
        }
    }
}

@Composable
internal fun CampusPowerRoomPage(router: AppRouter) {
    var room by remember { mutableStateOf(CampusPowerRoom.saved()) }
    val directory = rememberCampusQuery<CampusPower>()
    launchCampusQuery(directory, load = ::loadCampusPowerDirectory)
    CampusPage(CampusStr.powerRoom(), router) {
        item { TextField(room, { room = it }, Modifier.fillMaxWidth(), label = CampusStr.room(), singleLine = true) }
        queryStatus(directory)
        item {
            FlatTextButton(CampusStr.roomSaved(), modifier = Modifier.fillMaxWidth(),
                enabled = directory.value != null, onClick = {
                    val value = room.trim()
                    if (value.isEmpty() || directory.value?.isKnownRoom(value) == true) {
                        CampusPowerRoom.save(value)
                        router.popBack()
                    } else showToast(CampusStr.roomError())
                })
        }
    }
}

@Composable
internal fun CampusPowerPage(router: AppRouter, credentials: CampusCredentials) {
    val roomChange by CampusPowerRoom.changes.collectAsState()
    val room = roomChange ?: remember { CampusPowerRoom.saved() }
    val unitChange by CampusPowerRoom.moneyChanges.collectAsState()
    val money = unitChange ?: remember { CampusPowerRoom.showMoney() }
    val defaultRange = remember { campusDefaultRange() }
    val minimum = remember(credentials) { campusCardRange(credentials.studentId).first }
    var range by remember(room, credentials) { mutableStateOf(defaultRange) }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.power(room, range))
    var base by remember(room, credentials, defaultRange) {
        mutableStateOf(CampusServiceCache.read(credentials, CampusServiceCache.power(room, defaultRange))?.data)
    }
    var refreshCount by remember(room, credentials) { mutableStateOf(0) }
    val load: suspend () -> CampusPowerResult = {
        val selected = range
        loadCampusPowerDirectory().query(room, selected.first, selected.second)
    }
    ReceiveCampusRange(CampusDestination.PowerDates) {
        range = it
    }
    if (room.isNotBlank()) launchCampusQuery(query, refreshToken = if (range == defaultRange) refreshCount else 0, load = load)
    LaunchedEffect(query.value) {
        if (base == null || range == defaultRange) base = query.value ?: base
    }
    CampusPage(CampusStr.power(), router, onRefresh = {
        if (room.isNotBlank()) {
            range = defaultRange
            refreshCount++
        }
    }) {
        if (room.isBlank()) {
            item {
                FlatTextButton(CampusStr.configureRoom(), modifier = Modifier.fillMaxWidth(),
                    onClick = { router.navigate(AppRoute.Campus(CampusDestination.PowerRoom)) })
            }
            return@CampusPage
        }
        item { Text(room, style = NexioTheme.textStyles.title3) }
        base?.let { result ->
            item {
                CampusMetricGrid(buildList {
                    add(CampusMetric(CampusStr.yesterdayBalance(), campusPowerAmount(result.balance, money)))
                    val currency = CampusStr.cardCurrency()
                    val unit = CampusStr.powerUnits()
                    add(CampusMetric(CampusStr.rateToggle(), if (money) "${campusDecimal(1 / PowerPrice)} $unit/$currency"
                        else "$PowerPrice $currency/$unit", onClick = { CampusPowerRoom.saveMoney(!money) }))
                    if (result.totalUsage.isNotBlank()) add(CampusMetric(
                        if (money) CampusStr.monthCost() else CampusStr.monthPower(), campusPowerAmount(result.totalUsage, money)))
                    result.estimate?.let { add(CampusMetric(CampusStr.remainingDays(), CampusStr.powerDays(it.toString()))) }
                }, prominent = true)
            }
        }
        item { CampusDateField(range, !query.loading) { router.openCampusRange(CampusDestination.PowerDates, range, minimum) } }
        queryStatus(query)
        val active = query.value ?: base.takeIf { range == defaultRange }
        val readings = active?.readings.orEmpty()
        if (active != null) item { CampusPowerChart(readings, money) }
        item { Text(CampusStr.dailyPower(), style = NexioTheme.textStyles.title4) }
        if (readings.isEmpty() && !query.loading && query.error == null) item { CampusEmpty(CampusStr.empty()) }
        items(readings) { reading ->
            Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(reading.date.toString(), style = NexioTheme.textStyles.body1)
                    Text(campusPowerAmount(reading.amount, money), style = NexioTheme.textStyles.body1)
                }
            }
        }
    }
}

@Composable
private fun CampusPowerChart(data: List<CampusPowerUsage>, money: Boolean) {
    val cutoff = campusDefaultRange().first
    val points = remember(data, money, cutoff) {
        data.filter { it.date >= cutoff }.sortedBy { it.date }.mapNotNull { reading ->
            reading.amount.toDoubleOrNull()?.takeIf { it.isFinite() && it >= 0 }?.let { amount ->
                reading.date to (if (money) amount * PowerPrice else amount).toFloat()
            }
        }
    }
    if (points.isEmpty()) {
        CampusNote(CampusStr.powerChartEmpty())
        return
    }
    val colors = NexioTheme.colorScheme
    val textStyle = NexioTheme.textStyles.footnote2.copy(color = colors.onSurfaceVariantSummary)
    val measurer = rememberTextMeasurer()
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Canvas(Modifier.fillMaxWidth().height(192.dp)) {
            val ceiling = points.maxOf { it.second }.coerceAtLeast(1f) * 1.1f
            val start = points.first().first.toEpochDays()
            val span = (points.last().first.toEpochDays() - start).toFloat()
            val left = 35.dp.toPx()
            val right = size.width - 12.dp.toPx()
            val top = 8.dp.toPx()
            val bottom = size.height - 24.dp.toPx()
            for (tick in 0..3) {
                val fraction = tick / 3f
                val y = bottom - (bottom - top) * fraction
                val label = measurer.measure(campusDecimal(ceiling * fraction.toDouble(), 1), style = textStyle)
                drawLine(colors.dividerLine, Offset(left, y), Offset(right, y))
                drawText(label, topLeft = Offset((left - 5.dp.toPx() - label.size.width).coerceAtLeast(0f), y - label.size.height / 2f))
            }
            val coords = points.map { (date, amount) ->
                val fraction = if (span == 0f) 0.5f else (date.toEpochDays() - start).toFloat() / span
                Offset(left + (right - left) * fraction, bottom - (bottom - top) * amount / ceiling)
            }
            val path = Path().apply {
                moveTo(coords.first().x, coords.first().y)
                coords.drop(1).forEach { lineTo(it.x, it.y) }
            }
            drawPath(path, colors.primary, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            val labelStep = (points.size + 4) / 5
            coords.forEachIndexed { index, point ->
                drawCircle(colors.primary, radius = 2.dp.toPx(), center = point)
                if (index == 0 || index == points.lastIndex || index % labelStep == 0 && index + labelStep / 2 < points.lastIndex) {
                    val date = points[index].first
                    val label = measurer.measure("${date.month.number}/${date.day}", style = textStyle)
                    val x = (point.x - label.size.width / 2f).coerceIn(0f, (size.width - label.size.width).coerceAtLeast(0f))
                    drawText(label, topLeft = Offset(x, bottom + 7.dp.toPx()))
                }
            }
        }
    }
}

private const val PowerPrice = 0.54

internal fun campusDecimal(value: Double, digits: Int = 2): String {
    if (!value.isFinite()) return "–"
    val factor = if (digits == 1) 10 else 100
    val scaled = (abs(value) * factor).roundToLong()
    val sign = if (value < 0 && scaled != 0L) "-" else ""
    return sign + (scaled / factor) + "." + (scaled % factor).toString().padStart(digits, '0')
}

internal fun campusPowerAmount(raw: String, money: Boolean): String {
    val value = raw.toDoubleOrNull() ?: return "–"
    return if (money) "${campusDecimal(value * PowerPrice)} ${CampusStr.cardCurrency()}"
    else "${campusDecimal(value)} ${CampusStr.powerUnits()}"
}

internal object CampusPowerRoom {
    val changes = MutableStateFlow<String?>(null)
    val moneyChanges = MutableStateFlow<Boolean?>(null)
    private val store get() = AppStorage.store("campus_services")

    fun saved(): String = store.getStringOrNull("power_room").orEmpty()
    fun showMoney(): Boolean = store.getBoolean("power_money", false)

    fun save(room: String) {
        store.edit { putString("power_room", room) }
        changes.value = room
    }

    fun saveMoney(money: Boolean) {
        store.edit { putBoolean("power_money", money) }
        moneyChanges.value = money
    }
}

@OptIn(ExperimentalResourceApi::class)
internal suspend fun loadCampusPowerDirectory(): CampusPower =
    CampusPower(Res.readBytes("files/campus/rooms.tsv"), Res.readBytes("files/campus/gb18030.bin"))

@Composable
private fun CampusDateField(range: Pair<LocalDate, LocalDate>, enabled: Boolean, onClick: () -> Unit) {
    val dates = if (range.first == range.second) range.first.toString() else "${range.first} ~ ${range.second}"
    FlatTextButton(
        dates, onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth(),
        cornerRadius = 20.dp, minHeight = 54.dp, textStyle = NexioTheme.textStyles.body1,
    )
}

private object CampusDateResults {
    val pending = MutableStateFlow<Map<CampusDestination, Pair<LocalDate, LocalDate>>>(emptyMap())
}

private fun AppRouter.openCampusRange(destination: CampusDestination, range: Pair<LocalDate, LocalDate>, minimum: LocalDate) {
    navigate(AppRoute.Campus(destination, "${range.first},${range.second},$minimum"))
}

@Composable
private fun ReceiveCampusRange(destination: CampusDestination, update: (Pair<LocalDate, LocalDate>) -> Unit) {
    val pending by CampusDateResults.pending.collectAsState()
    val result = pending[destination]
    LaunchedEffect(result) {
        if (result != null) {
            update(result)
            CampusDateResults.pending.value = CampusDateResults.pending.value - destination
        }
    }
}

@Composable
internal fun CampusDateRangePage(router: AppRouter, route: AppRoute.Campus) {
    val today = todayLocalDate()
    val arguments = remember(route) {
        route.argument.orEmpty().split(',').mapNotNull { runCatching { LocalDate.parse(it) }.getOrNull() }
    }
    val minimum = minOf(arguments.getOrNull(2) ?: campusDefaultRange(today).first, today)
    val initialStart = arguments.firstOrNull()?.coerceIn(minimum, today) ?: minimum
    val initialEnd = arguments.getOrNull(1)?.coerceIn(initialStart, today) ?: today
    var range by remember(route) { mutableStateOf(initialStart to initialEnd) }
    var anchor by remember(route) { mutableStateOf<LocalDate?>(null) }
    val monthCount = (today.year - minimum.year) * 12 + today.month.ordinal - minimum.month.ordinal + 1
    val weekdayLabels = holidayCalendarStrings().weekdayLabels
    val monthTitle = holidayCalendarStrings().monthTitle

    CampusDocument(CampusStr.chooseDates(), router) { _, _ ->
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()
            .padding(top = CollapsibleTopAppBarDefaults.CollapsedHeight), horizontalAlignment = Alignment.CenterHorizontally) {
            LazyColumn(
                Modifier.widthIn(max = 560.dp).fillMaxWidth().weight(1f),
                reverseLayout = true, contentPadding = PaddingValues(CampusPageGutter),
                verticalArrangement = Arrangement.spacedBy(CampusCardSpacing),
            ) {
                items(monthCount) { index ->
                    val month = LocalDate(today.year, today.month, 1) - DatePeriod(months = index)
                    CampusDateMonth(month, minimum, today, range, weekdayLabels,
                        monthTitle(month.year, month.month.ordinal + 1)) { selected ->
                        val start = anchor
                        range = if (start == null) selected to selected else minOf(start, selected) to maxOf(start, selected)
                        anchor = if (start == null) selected else null
                    }
                }
            }
            Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(horizontal = CampusPageGutter, vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(CampusCardSpacing)) {
                FlatTextButton(CampusStr.allDates(), modifier = Modifier.weight(1f), onClick = {
                    anchor = null
                    range = minimum to today
                })
                FlatTextButton(CampusStr.confirm(), modifier = Modifier.weight(1f), onClick = {
                    CampusDateResults.pending.value = CampusDateResults.pending.value + (route.destination to range)
                    router.popBack()
                })
            }
        }
    }
}

@Composable
private fun CampusDateMonth(
    month: LocalDate,
    minimum: LocalDate,
    today: LocalDate,
    range: Pair<LocalDate, LocalDate>,
    weekdays: List<String>,
    title: String,
    onSelect: (LocalDate) -> Unit,
) {
    val offset = month.dayOfWeek.isoDayNumber - 1
    val length = (month + DatePeriod(months = 1)).toEpochDays() - month.toEpochDays()
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(12.dp)) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(title, modifier = Modifier.padding(bottom = 12.dp), style = NexioTheme.textStyles.title4)
            Row(Modifier.fillMaxWidth()) {
                weekdays.forEach { label ->
                    Box(Modifier.weight(1f).height(28.dp), contentAlignment = Alignment.Center) { CampusSupportingText(label) }
                }
            }
            repeat((offset + length.toInt() + 6) / 7) { week ->
                Row(Modifier.fillMaxWidth()) {
                    repeat(7) { weekday ->
                        val day = 1 + week * 7 + weekday - offset
                        val cell = Modifier.weight(1f).height(42.dp)
                        if (day < 1 || day > length) {
                            Spacer(cell)
                        } else {
                            val date = LocalDate(month.year, month.month, day)
                            val enabled = date in minimum..today
                            CampusDateCell(date, today, range, enabled, cell, onSelect)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CampusDateCell(
    date: LocalDate, today: LocalDate, range: Pair<LocalDate, LocalDate>, enabled: Boolean,
    modifier: Modifier, onSelect: (LocalDate) -> Unit,
) {
    val colors = NexioTheme.colorScheme
    val start = date == range.first
    val end = date == range.second
    val endpoint = start || end
    val selected = date in range.first..range.second
    val isToday = date == today
    Box(
        modifier.selectable(selected, enabled = enabled, role = Role.Button, onClick = { onSelect(date) })
            .semantics { contentDescription = date.toString() },
        contentAlignment = Alignment.Center,
    ) {
        if (selected && range.first != range.second) {
            Box(
                Modifier.align(if (start) Alignment.CenterEnd else Alignment.CenterStart)
                    .fillMaxWidth(if (endpoint) 0.5f else 1f).height(34.dp)
                    .background(colors.primary.copy(alpha = 0.16f)),
            )
        }
        val indicator = Modifier.size(34.dp).background(if (endpoint) colors.primary else Color.Transparent, CircleShape)
            .then(if (isToday && !endpoint) Modifier.border(1.dp, colors.primary, CircleShape) else Modifier)
        Box(indicator, contentAlignment = Alignment.Center) {
            Text(date.day.toString(), style = NexioTheme.textStyles.body1, color = when {
                endpoint -> colors.onPrimary
                !enabled -> colors.onSurfaceVariantSummary.copy(alpha = 0.45f)
                date.dayOfWeek.isoDayNumber >= 6 -> colors.onSurfaceVariantSummary
                else -> colors.onSurface
            })
        }
    }
}
