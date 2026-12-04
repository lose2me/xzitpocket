package com.haooz.chedule.ui.activities

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.HttpTimeouts
import com.haooz.chedule.data.platform.UpdateRelease
import com.haooz.chedule.data.platform.XzitControl
import com.haooz.chedule.data.platform.createHttpService
import com.haooz.chedule.i18n.AboutStr
import com.haooz.chedule.i18n.ChromeStr
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.topappbar.CollapsibleTopAppBarDefaults
import com.haooz.nexioui.topappbar.SharedScrollBehavior
import com.haooz.nexioui.topappbar.collapsibleTopInset
import kotlinx.coroutines.CancellationException

@Composable
fun ChangelogScreen(scrollBehavior: SharedScrollBehavior?) {
    var refresh by remember { mutableIntStateOf(0) }
    var loading by remember { mutableStateOf(true) }
    var release by remember { mutableStateOf<UpdateRelease?>(null) }
    val http = remember { createHttpService(HttpTimeouts(connectSeconds = 10, readSeconds = 10)) }

    LaunchedEffect(refresh) {
        try {
            val response = http.get(XzitControl.RELEASE_URL)
            check(response.isSuccessful)
            release = XzitControl.parseRelease(response.text)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            release = null
        } finally {
            loading = false
        }
    }

    Column(
        modifier = Modifier.fillMaxSize()
            .collapsibleTopInset(scrollBehavior)
            .then(scrollBehavior?.let { Modifier.nestedScroll(it.nestedScrollConnection) } ?: Modifier)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp)
            .padding(top = CollapsibleTopAppBarDefaults.CollapsedHeight + 16.dp, bottom = 48.dp),
    ) {
        Card(modifier = Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    when {
                        loading -> ChromeStr.updating()
                        else -> release?.let { AboutStr.latestVersionN(it.tagName) }
                            ?: AboutStr.versionInfoNotFound()
                    },
                )
                release?.let { Text(it.body.ifBlank { AboutStr.updateHasNoNotes() }) }
                FlatTextButton(
                    text = AboutStr.checkForUpdates(),
                    enabled = !loading,
                    onClick = {
                        loading = true
                        refresh++
                    },
                )
            }
        }
    }
}
