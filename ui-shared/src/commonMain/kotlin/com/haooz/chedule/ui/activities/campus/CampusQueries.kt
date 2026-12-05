package com.haooz.chedule.ui.activities.campus

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.CampusAcademic
import com.haooz.chedule.data.platform.CampusAcademicResult
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.data.platform.CampusRecord
import com.haooz.chedule.data.platform.CampusServiceCache
import com.haooz.chedule.data.platform.CampusRequirement
import com.haooz.chedule.data.platform.CampusTerm
import com.haooz.chedule.data.platform.currentCampusTerm
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.nexioui.arrowpreference.ArrowPreference
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.divider.HorizontalDivider
import com.haooz.nexioui.icon.NexioIcons
import com.haooz.nexioui.icon.extended.Alarm
import com.haooz.nexioui.icon.extended.ChevronForward
import com.haooz.nexioui.icon.extended.Location
import com.haooz.nexioui.overlaydialog.OverlayDialog
import com.haooz.nexioui.progressindicator.CircularProgressIndicator
import com.haooz.nexioui.progressindicator.LinearProgressIndicator
import com.haooz.nexioui.segmentedcontrol.SegmentedControl
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.nexioui.topappbar.CollapsibleTopAppBarDefaults
import com.haooz.nexioui.topappbar.SharedScrollBehavior
import kotlinx.coroutines.launch

@Composable
internal fun CampusExamsPage(router: AppRouter, credentials: CampusCredentials) {
    val api = remember { CampusAcademic() }
    val term = remember { currentCampusTerm() }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.exams(term))
    launchCampusQuery(query) { api.exams(credentials, term) }
    CampusPage(CampusStr.examSchedule(), router, onRefresh = {
        query.run(keepData = true) { api.exams(credentials, term, force = true) }
    }) {
        queryStatus(query)
        query.value?.let { records ->
            val exams = upcomingCampusExams(records)
            if (exams.isEmpty()) item { CampusEmpty(CampusStr.noExams()) }
            items(exams) { exam -> CampusExamCard(exam) }
        }
    }
}

@Composable
private fun CampusExamCard(exam: CampusRecord) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(exam.title, Modifier.weight(1f), style = NexioTheme.textStyles.title4)
            val location = exam.value(CampusField.Location)
            if (location.isNotBlank()) {
                CampusIcon(NexioIcons.Location, Modifier.size(16.dp))
                CampusSupportingText(location, Modifier.widthIn(max = 136.dp), maxLines = 2)
            }
            if (exam.value(CampusField.Resit).isNotBlank()) {
                CampusBadge(CampusStr.resit(), NexioTheme.colorScheme.error)
            }
        }
        val time = exam.value(CampusField.Time)
        if (time.isNotBlank()) {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CampusIcon(NexioIcons.Alarm, Modifier.size(16.dp))
                CampusSupportingText(time, Modifier.weight(1f))
                campusExamCountdown(time)?.let { CampusSupportingText(it) }
            }
        }
    }
}

@Composable
internal fun CampusTextbooksPage(router: AppRouter, credentials: CampusCredentials) {
    val api = remember { CampusAcademic() }
    val options = rememberCachedCampusQuery(credentials, CampusServiceCache.textbookTerms)
    var chosen by remember(credentials) { mutableStateOf<CampusTerm?>(null) }
    var choosing by remember { mutableStateOf(false) }
    val term = chosen ?: remember { currentCampusTerm() }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.textbooks(term))
    val load: suspend () -> List<CampusRecord> = { api.textbooks(credentials, term) }
    launchCampusQuery(query, term, load = load)
    CampusPage(CampusStr.textbooks(), router, onRefresh = { query.run(keepData = true, load = load) }) {
        item {
            CampusSemesterControl(campusTermLabel(term)) {
                if (!options.loading) options.load(keepData = true) { api.textbookTerms(credentials) }
                choosing = true
            }
        }
        queryStatus(query)
        query.value?.let { books ->
            if (books.isEmpty()) item { CampusEmpty(CampusStr.noTextbooks()) }
            else {
                item { CampusCenteredHint(CampusStr.bookCount(books.size)) }
                items(books) { CampusBookCard(it) }
            }
        }
    }
    CampusTermDialog(choosing, options.value.orEmpty().ifEmpty { campusTermOptions(term) }, { choosing = false }) {
        chosen = it
    }
}

@Composable
private fun CampusBookCard(book: CampusRecord) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Text("《${book.title}》", style = NexioTheme.textStyles.title4, maxLines = 1, overflow = TextOverflow.Ellipsis)
        val info = book.details.filter { it.field != CampusField.Note }.flatMap { it.value.split(" · ") }
        val course = book.value(CampusField.Note)
        if (course.isNotBlank() || info.isNotEmpty()) {
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically) {
                if (course.isNotBlank()) CampusBadge(course, NexioTheme.colorScheme.primary)
                if (info.isNotEmpty()) {
                    Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        info.forEach { label -> CampusBadge(label) }
                    }
                }
            }
        }
    }
}

@Composable
internal fun CampusAcademicPage(router: AppRouter, credentials: CampusCredentials) {
    val api = remember { CampusAcademic() }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.academic)
    var gradeTerm by remember(credentials) { mutableStateOf<String?>(null) }
    var choosing by remember { mutableStateOf(false) }
    val load: suspend () -> CampusAcademicResult = { api.academicStatus(credentials) }
    launchCampusQuery(query, load = load)
    val terms = query.value?.grades.orEmpty().mapNotNull(::gradeTermLabel).distinct().sortedDescending()
    val selectedTerm = gradeTerm?.takeIf { it in terms } ?: terms.firstOrNull()
    CampusTabbedPage(CampusStr.academic(), router, listOf(CampusStr.subjectGrades(), CampusStr.academicOverview()),
        onRefresh = { query.run(keepData = true, load = load) }) { tab, scroll ->
        CampusPageList(scroll, belowHeader = true) {
            queryStatus(query)
            query.value?.let { result ->
                if (tab == 0) {
                    val grades = result.grades.filter { selectedTerm == null || gradeTermLabel(it) == selectedTerm }
                    if (selectedTerm != null) item { CampusSemesterControl(selectedTerm) { choosing = true } }
                    if (grades.isEmpty()) item { CampusEmpty(CampusStr.empty()) }
                    else {
                        item { CampusGradeSummary(grades) }
                        items(grades) { CampusGradeCard(it) }
                    }
                } else {
                    val summary = result.summary
                    if (summary == null) item { CampusEmpty(CampusStr.empty()) }
                    else {
                        item { CampusGpaCard(summary) }
                        item {
                            Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
                                CampusCreditProgress(summary)
                                result.requirements.forEachIndexed { index, requirement ->
                                    if (index > 0) HorizontalDivider()
                                    CampusRequirementRow(requirement, api, credentials, initiallyExpanded = requirement.children.isNotEmpty())
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if (choosing) OverlayDialog(show = true, title = CampusStr.terms(), onDismissRequest = { choosing = false }) {
        Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState())) {
            terms.forEach { term ->
                ArrowPreference(term, onClick = { gradeTerm = term; choosing = false })
            }
        }
    }
}

@Composable
internal fun CampusTabbedPage(
    title: String,
    router: AppRouter,
    tabs: List<String>,
    onRefresh: (() -> Unit)? = null,
    swipeEnabled: Boolean = true,
    onPageChanged: (Int) -> Unit = {},
    content: @Composable (Int, SharedScrollBehavior) -> Unit,
) {
    val pager = rememberPagerState { tabs.size }
    val scope = rememberCoroutineScope()
    LaunchedEffect(pager.currentPage) { onPageChanged(pager.currentPage) }
    CampusDocument(title, router, onRefresh) { scroll, backdrop ->
        Column(Modifier.fillMaxSize().statusBarsPadding().padding(top = CollapsibleTopAppBarDefaults.CollapsedHeight)) {
            SegmentedControl(tabs, pager.currentPage, { target ->
                if (swipeEnabled) scope.launch { pager.animateScrollToPage(target) }
            }, backdrop, modifier = Modifier.fillMaxWidth().padding(horizontal = CampusPageGutter, vertical = 8.dp))
            HorizontalPager(pager, Modifier.fillMaxWidth().weight(1f), userScrollEnabled = swipeEnabled) { index ->
                content(index, scroll)
            }
        }
    }
}

private fun gradeTermLabel(record: CampusRecord): String? =
    record.details.filter { it.field == CampusField.Year || it.field == CampusField.Term }
        .joinToString(" · ") { it.value }.takeIf(String::isNotBlank)

@Composable
private fun CampusSemesterControl(selected: String, onClick: () -> Unit) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
        ArrowPreference(CampusStr.terms(), summary = selected, onClick = onClick)
    }
}

private fun gradeBand(raw: String): Int? {
    val score = raw.trim().toDoubleOrNull()
    return if (score != null && score.isFinite()) when {
        score >= 90 -> 0
        score >= 80 -> 1
        score >= 60 -> 2
        else -> 3
    } else when (raw.trim().lowercase()) {
        "优秀", "excellent" -> 0
        "良好", "good" -> 1
        "中等", "及格", "合格", "通过", "pass", "passed" -> 2
        "不及格", "不合格", "未通过", "fail", "failed" -> 3
        else -> null
    }
}

@Composable
private fun bandColors(): List<Color> = listOf(
    NexioTheme.colorScheme.primary, NexioTheme.colorScheme.onSurface,
    NexioTheme.colorScheme.onSurfaceVariantSummary, NexioTheme.colorScheme.error,
)

@Composable
private fun CampusGradeSummary(grades: List<CampusRecord>) {
    val summary = remember(grades) {
        val credited = grades.mapNotNull { record ->
            val point = record.value(CampusField.GradePoint).toDoubleOrNull()?.takeIf { it.isFinite() && it > 0 }
            val credit = record.value(CampusField.CourseCredit).toDoubleOrNull()?.takeIf { it.isFinite() && it > 0 }
            if (point == null || credit == null) null else credit to point
        }
        val credits = credited.sumOf { it.first }
        val gpa = if (credits > 0) credited.sumOf { (credit, point) -> credit * point } / credits else 0.0
        val bands = grades.mapNotNull { gradeBand(it.value(CampusField.Grade)) }.groupingBy { it }.eachCount()
        Triple(credits, gpa, bands)
    }
    val colors = bandColors()
    val labels = CampusStr.gradeBands().split('|')
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            CampusSupportingText("${CampusStr.semesterCredits()} ${campusDecimal(summary.first, 1)}")
            CampusSupportingText("${CampusStr.semesterGpa()} ${campusDecimal(summary.second)} / 5.0")
        }
        if (summary.third.isNotEmpty()) {
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                summary.third.entries.sortedBy { it.key }.forEach { (index, count) ->
                    Box(Modifier.weight(count.toFloat()).height(8.dp).clip(RoundedCornerShape(4.dp)).background(colors[index]))
                }
            }
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                summary.third.entries.sortedBy { it.key }.forEach { (index, count) ->
                    Text("${labels[index]} ${CampusStr.courseCount(count)}", Modifier.weight(1f),
                        color = colors[index], style = NexioTheme.textStyles.footnote2, maxLines = 2)
                }
            }
        }
    }
}

@Composable
private fun CampusGradeCard(record: CampusRecord) {
    val grade = record.value(CampusField.Grade)
    val category = listOf(record.value(CampusField.CourseCode), record.value(CampusField.Department)).filter(String::isNotBlank)
    val colors = bandColors()
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(record.title, style = NexioTheme.textStyles.title4, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (category.isNotEmpty()) CampusSupportingText(category.joinToString(" · "), maxLines = 1)
            }
            Column(Modifier.widthIn(min = 62.dp), horizontalAlignment = Alignment.End) {
                val credit = record.value(CampusField.CourseCredit)
                if (credit.isNotBlank()) CampusSupportingText("$credit ${CampusStr.field(CampusField.CourseCredit)}")
                Text(grade.ifBlank { "–" }, style = NexioTheme.textStyles.title2,
                    color = gradeBand(grade)?.let(colors::get) ?: NexioTheme.colorScheme.onSurface)
            }
        }
    }
}

@Composable
private fun CampusGpaCard(summary: CampusRecord) {
    val gpa = summary.value(CampusField.Gpa).toDoubleOrNull()?.takeIf(Double::isFinite) ?: 0.0
    val progress = (gpa / 5.0).coerceIn(0.0, 1.0)
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween) {
            Column {
                Text(CampusStr.field(CampusField.Gpa), style = NexioTheme.textStyles.title4)
                CampusSupportingText("${campusDecimal(gpa)} / 5.0")
            }
            Box(contentAlignment = Alignment.Center) {
                CircularProgressIndicator(size = 40.dp, progress = progress.toFloat())
                Text("${(progress * 100).toInt()}%", style = NexioTheme.textStyles.footnote2)
            }
        }
    }
}

@Composable
private fun CampusCreditProgress(summary: CampusRecord) {
    val total = summary.value(CampusField.RequiredCredit)
    val earned = summary.value(CampusField.EarnedCredit)
    val max = total.toDoubleOrNull()?.takeIf { it.isFinite() && it > 0 }
    val value = earned.toDoubleOrNull()?.takeIf(Double::isFinite) ?: 0.0
    val ratio = if (max == null) 0f else (value / max).coerceIn(0.0, 1.0).toFloat()
    Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        CampusSupportingText("${CampusStr.creditProgress()} ${campusDecimal(ratio * 100.0, 1)}%")
        Text("${earned.ifBlank { "–" }} / ${total.ifBlank { "–" }}", style = NexioTheme.textStyles.body1)
    }
    LinearProgressIndicator(Modifier.fillMaxWidth().padding(bottom = 8.dp), progress = ratio)
}

@Composable
private fun CampusRequirementRow(
    node: CampusRequirement,
    api: CampusAcademic,
    credentials: CampusCredentials,
    initiallyExpanded: Boolean = false,
) {
    var expanded by remember(node) { mutableStateOf(initiallyExpanded) }
    val courses = rememberCampusQuery<List<CampusRecord>>(node, credentials)
    val source = node.courseSource
    val expandable = source != null || node.children.isNotEmpty()
    LaunchedEffect(expanded) {
        if (expanded && source != null && courses.value == null && !courses.loading) {
            courses.run { api.requirementCourses(credentials, source) }
        }
    }
    Row(Modifier.fillMaxWidth()
        .then(if (expandable) Modifier.clickable { expanded = !expanded } else Modifier)
        .padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(node.record.title, style = NexioTheme.textStyles.body1)
            val summary = node.record.details.joinToString(" · ") { detail -> CampusStr.field(detail.field) + " " + detail.value }
            if (summary.isNotBlank()) CampusSupportingText(summary)
        }
        if (expandable) {
            CampusIcon(NexioIcons.ChevronForward, Modifier.size(18.dp).rotate(if (expanded) -90f else 90f))
        }
    }
    if (expanded) Column(Modifier.padding(start = 12.dp)) {
        node.children.forEach { child -> CampusRequirementRow(child, api, credentials) }
        if (courses.loading) CampusLoading()
        courses.error?.let { CampusSupportingText(campusError(it)) }
        courses.value?.let { if (it.isEmpty()) CampusEmpty(CampusStr.empty()) else RequirementCourseTable(it) }
    }
}

@Composable
private fun RequirementCourseTable(courses: List<CampusRecord>) {
    val columns = listOf(CampusField.CourseCode, CampusField.CourseCredit, CampusField.Grade, CampusField.GradePoint,
        CampusField.Status, CampusField.ClassHours, CampusField.Year, CampusField.Term, CampusField.Category,
        CampusField.Type, CampusField.MakeupGrade, CampusField.RetakeGrade, CampusField.SuggestedYear, CampusField.SuggestedTerm)
    Column(Modifier.horizontalScroll(rememberScrollState()).padding(bottom = 8.dp)) {
        Row {
            CampusSupportingText(CampusStr.field(CampusField.CourseName), Modifier.width(160.dp))
            columns.forEach { CampusSupportingText(CampusStr.field(it), Modifier.width(92.dp)) }
        }
        courses.forEach { record ->
            HorizontalDivider()
            Row(Modifier.padding(vertical = 6.dp)) {
                Text(record.title, Modifier.width(160.dp), style = NexioTheme.textStyles.body2)
                columns.forEach { field -> CampusSupportingText(record.value(field).ifBlank { "–" }, Modifier.width(92.dp)) }
            }
        }
    }
}
