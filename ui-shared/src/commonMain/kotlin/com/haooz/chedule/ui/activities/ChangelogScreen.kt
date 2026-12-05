package com.haooz.chedule.ui.activities

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.UpdateRelease
import com.haooz.chedule.data.platform.XzitControl
import com.haooz.chedule.i18n.AboutStr
import com.haooz.chedule.ui.components.pageTopExtra
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.nexioui.arrowpreference.ArrowPreference
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.cardexpand.CardExpand
import com.haooz.nexioui.progressindicator.CircularProgressIndicator
import com.haooz.nexioui.scaffold.Scaffold
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.nexioui.topappbar.CollapsibleTopAppBarDefaults
import com.haooz.nexioui.topappbar.SharedScrollBehavior
import com.haooz.nexioui.topappbar.collapsibleTopInset
import com.haooz.nexioui.window.isTabletWidth

@Composable
fun ChangelogScreen(scrollBehavior: SharedScrollBehavior?, initialRelease: UpdateRelease? = null) {
    var refresh by remember { mutableIntStateOf(0) }
    var loading by remember(initialRelease) { mutableStateOf(initialRelease == null) }
    var release by remember(initialRelease) { mutableStateOf(initialRelease) }
    LaunchedEffect(initialRelease, refresh) {
        if (initialRelease == null || refresh != 0) {
            loading = true
            try {
                release = XzitControl.fetchRelease()
            } finally {
                loading = false
            }
        }
    }

    val isTablet = isTabletWidth()
    val horizontalPadding = if (isTablet) 20.dp else 16.dp
    Scaffold(topBar = {}) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize()
                .collapsibleTopInset(scrollBehavior)
                .then(scrollBehavior?.let { Modifier.nestedScroll(it.nestedScrollConnection) } ?: Modifier),
            contentPadding = PaddingValues(
                start = horizontalPadding,
                end = horizontalPadding,
                top = padding.calculateTopPadding() + CollapsibleTopAppBarDefaults.CollapsedHeight +
                    pageTopExtra(isTablet, hasSmallTitle = false),
                bottom = padding.calculateBottomPadding() + 32.dp,
            ),
        ) {
            val current = release
            item {
                when {
                    loading -> Box(Modifier.fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(size = 24.dp)
                    }
                    current == null -> Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                        ArrowPreference(
                            title = AboutStr.versionInfoNotFound(),
                            summary = AboutStr.checkForUpdates(),
                            onClick = { refresh++ },
                        )
                    }
                    else -> ReleaseChangelogCard(current)
                }
            }
        }
    }
}

@Composable
private fun ReleaseChangelogCard(release: UpdateRelease) {
    var expanded by remember(release.tagName) { mutableStateOf(true) }
    val lines = remember(release.body) { releaseNoteLines(release.body) }
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
        ArrowPreference(
            title = AboutStr.latestPublishedVersionN(release.tagName),
            summary = release.createdAt.substringBefore('T').takeIf(String::isNotBlank),
            onClick = { expanded = !expanded },
        )
        CardExpand(visible = expanded) {
            Column(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                val styles = NexioTheme.textStyles
                val supportingColor = NexioTheme.colorScheme.onSurfaceVariantSummary
                if (lines.isEmpty()) {
                    Text(AboutStr.updateHasNoNotes(), style = styles.body2, color = supportingColor)
                }
                lines.forEach { line ->
                    if (line.heading) {
                        Text(line.body, modifier = Modifier.padding(top = 8.dp), style = styles.title4)
                    } else if (line.marker.isNotEmpty()) {
                        Row(
                            Modifier.fillMaxWidth().padding(start = (line.indent * 12).dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text(line.marker, style = styles.body2, color = supportingColor)
                            Text(line.body, Modifier.weight(1f), style = styles.body2)
                        }
                    } else {
                        Text(line.body, style = styles.body2)
                    }
                }
            }
        }
    }
}

private data class ReleaseNoteLine(
    val body: AnnotatedString,
    val heading: Boolean = false,
    val marker: String = "",
    val indent: Int = 0,
)

private val releaseHeading = Regex("^#{1,6} +(.+)$")
private val releaseBullet = Regex("""^([-+*]|\d+[.)])\s+(.+)$""")
private val releaseBold = Regex("""\*\*([^*]+)\*\*""")

private fun releaseNoteLines(markdown: String): List<ReleaseNoteLine> =
    markdown.lineSequence().mapNotNull { raw ->
        val line = raw.trim()
        if (line.isEmpty()) return@mapNotNull null
        val heading = releaseHeading.matchEntire(line)
        val bullet = releaseBullet.matchEntire(line)
        val body = heading?.groupValues?.get(1) ?: bullet?.groupValues?.get(2) ?: line
        val marker = bullet?.groupValues?.get(1)?.let {
            if (it.length == 1) "•" else it
        }.orEmpty()
        ReleaseNoteLine(
            body = buildAnnotatedString {
                var cursor = 0
                releaseBold.findAll(body).forEach { match ->
                    append(body.substring(cursor, match.range.first))
                    withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(match.groupValues[1]) }
                    cursor = match.range.last + 1
                }
                append(body.substring(cursor))
            },
            heading = heading != null,
            marker = marker,
            indent = ((raw.length - raw.trimStart().length) / 2).coerceAtMost(2),
        )
    }.toList()

internal fun prettyReleaseBody(markdown: String): String =
    releaseNoteLines(markdown).joinToString("\n") { line ->
        if (line.marker.isEmpty()) line.body.text else "${line.marker} ${line.body.text}"
    }
