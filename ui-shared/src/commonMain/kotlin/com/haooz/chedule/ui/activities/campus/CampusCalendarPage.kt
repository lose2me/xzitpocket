package com.haooz.chedule.ui.activities.campus

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.CampusSchoolCalendar
import com.haooz.chedule.data.platform.ScheduleEffects
import com.haooz.chedule.data.platform.SchoolCalendarDay
import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.data.repo.CourseRepository
import com.haooz.chedule.data.util.todayLocalDate
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.ui.activities.holidayCalendarStrings
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.theme.NexioTheme
import kotlinx.coroutines.withContext
import kotlinx.datetime.DayOfWeek
import kotlinx.datetime.isoDayNumber
import kotlinx.datetime.number

@Composable
internal fun CampusCalendarPage(router: AppRouter) {
    val query = rememberCampusQuery<List<SchoolCalendarDay>>()
    launchCampusQuery(query) { CampusSchoolCalendar.load() }
    CampusPage(CampusStr.calendar(), router, onRefresh = {
        query.run(keepData = true) {
            val days = CampusSchoolCalendar.load(force = true)
            withContext(ioDispatcher) {
                if (CampusSchoolCalendar.apply(CourseRepository.getInstance().getCurrentScheduleId(), days)) {
                    ScheduleEffects.rescheduleReminders()
                }
            }
            days
        }
    }) {
        queryStatus(query)
        query.value?.takeIf { it.isNotEmpty() }?.let { days ->
            item { CampusCalendarLegend() }
            item { CampusCalendarGrid(days) }
        }
    }
}

@Composable
private fun CampusCalendarLegend() {
    val colors = NexioTheme.colorScheme
    Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            CampusCalendarKey(CampusStr.calendarWeekend(), colors.secondaryContainer)
            CampusCalendarKey(CampusStr.makeupDay(), colors.primaryContainer)
            CampusCalendarKey(CampusStr.holiday(), colors.tertiaryContainer)
            CampusCalendarKey(CampusStr.calendarToday(), Color.Transparent, colors.primary)
        }
        CampusSupportingText(CampusStr.calendarChangeNote())
    }
}

@Composable
private fun CampusCalendarKey(label: String, fill: Color, stroke: Color = Color.Transparent) {
    val shape = RoundedCornerShape(4.dp)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(12.dp).background(fill, shape).border(1.dp, stroke, shape))
        CampusSupportingText(label)
    }
}

@Composable
private fun CampusCalendarGrid(days: List<SchoolCalendarDay>) {
    val today = todayLocalDate()
    val weeks = remember(days) {
        days.groupBy { day -> day.date.toEpochDays() - day.date.dayOfWeek.isoDayNumber + 1 }
            .entries.sortedBy { it.key }
    }
    val colors = NexioTheme.colorScheme
    val shape = RoundedCornerShape(6.dp)
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(12.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                (listOf(CampusStr.week()) + holidayCalendarStrings().weekdayLabels).forEach { label ->
                    Box(Modifier.weight(1f).height(24.dp), contentAlignment = Alignment.Center) {
                        CampusSupportingText(label)
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                Column(Modifier.weight(1f).background(colors.secondaryContainer, shape)) {
                    weeks.forEach { (monday, _) ->
                        val week = (monday - weeks.first().key) / 7 + 1
                        Box(Modifier.fillMaxWidth().height(46.dp), contentAlignment = Alignment.Center) {
                            CampusSupportingText(week.toString())
                        }
                    }
                }
                Column(Modifier.weight(7f)) {
                    weeks.forEach { (_, entries) ->
                        val week = remember(entries) { entries.associateBy { it.date.dayOfWeek } }
                        Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            DayOfWeek.entries.forEach { day ->
                                Box(Modifier.weight(1f).height(46.dp).padding(vertical = 1.dp)) {
                                    week[day]?.let { CampusCalendarCell(it, today == it.date) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CampusCalendarCell(day: SchoolCalendarDay, today: Boolean) {
    val colors = NexioTheme.colorScheme
    val shape = RoundedCornerShape(6.dp)
    val fill = when {
        day.holiday -> colors.tertiaryContainer
        day.followDate != null -> colors.primaryContainer
        day.date.dayOfWeek.isoDayNumber >= 6 -> colors.secondaryContainer
        else -> colors.surfaceContainer
    }
    val label = if (day.date.day == 1) "${day.date.month.number}.1" else day.date.day.toString()
    Column(
        Modifier.fillMaxWidth().height(44.dp).background(fill, shape)
            .border(if (today) 1.5.dp else 0.5.dp, if (today) colors.primary else colors.dividerLine, shape)
            .padding(horizontal = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(label, style = NexioTheme.textStyles.footnote1)
        if (day.name.isNotBlank()) {
            Text(day.name, style = NexioTheme.textStyles.footnote2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}
