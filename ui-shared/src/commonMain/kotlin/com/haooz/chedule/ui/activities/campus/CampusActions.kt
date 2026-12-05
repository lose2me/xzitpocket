package com.haooz.chedule.ui.activities.campus

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.CampusCarrier
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusDevice
import com.haooz.chedule.data.platform.CampusEvaluation
import com.haooz.chedule.data.platform.CampusEvaluationResult
import com.haooz.chedule.data.platform.CampusEvaluationTask
import com.haooz.chedule.data.platform.CampusFailure
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.data.platform.CampusNetwork
import com.haooz.chedule.data.platform.CampusNetworkData
import com.haooz.chedule.data.platform.CampusRecord
import com.haooz.chedule.data.platform.CampusRepair
import com.haooz.chedule.data.platform.CampusRepairChoice
import com.haooz.chedule.data.platform.CampusRepairDetails
import com.haooz.chedule.data.platform.CampusRepairForm
import com.haooz.chedule.data.platform.CampusRepairImage
import com.haooz.chedule.data.platform.CampusRepairList
import com.haooz.chedule.data.platform.CampusServiceCache
import com.haooz.chedule.data.platform.HttpTimeouts
import com.haooz.chedule.data.platform.createHttpService
import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.data.platform.showToast
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.ui.components.sheetContentBottomInset
import com.haooz.chedule.ui.components.SettingInputRow
import com.haooz.chedule.ui.components.text.material.Text
import com.haooz.chedule.ui.navigation.AppRoute
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.ui.navigation.CampusDestination
import com.haooz.chedule.ui.utils.decodeImageBitmapPng
import com.haooz.nexioui.arrowpreference.ArrowPreference
import com.haooz.nexioui.blurbottomsheet.BlurBottomSheet
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.card.PressFeedbackType
import com.haooz.nexioui.icon.NexioIcons
import com.haooz.nexioui.icon.extended.Add
import com.haooz.nexioui.icon.extended.AddCircle
import com.haooz.nexioui.icon.extended.Blocklist
import com.haooz.nexioui.icon.extended.ChevronForward
import com.haooz.nexioui.icon.extended.Ok
import com.haooz.nexioui.icon.extended.Image
import com.haooz.nexioui.icon.extended.Link
import com.haooz.nexioui.icon.extended.MoreCircle
import com.haooz.nexioui.icon.extended.Remove
import com.haooz.nexioui.numberpicker.NumberPicker
import com.haooz.nexioui.overlaydialog.OverlayDialog
import com.haooz.nexioui.progressindicator.CircularProgressIndicator
import com.haooz.nexioui.textfield.TextField
import com.haooz.nexioui.theme.NexioTheme
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext

@Composable
internal fun CampusNetworkPage(router: AppRouter, credentials: CampusCredentials) {
    val service = remember { CampusNetwork() }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.network)
    val mutation = rememberCampusQuery<Unit>(credentials)
    val change by CampusActionResults.carrierChanges.collectAsState()
    var unbinding by remember { mutableStateOf<CampusDevice?>(null) }
    var pendingMac by remember { mutableStateOf<String?>(null) }
    val load: suspend () -> CampusNetworkData = {
        val result = service.query(credentials)
        if (!result.devicesAvailable && query.value?.devicesAvailable == true) {
            throw CampusFailure(CampusFailure.Kind.CampusNetwork)
        }
        result
    }
    launchCampusQuery(query, change, keepData = true, load = load)
    CampusPage(CampusStr.network(), router, onRefresh = { query.run(keepData = true, load = load) }) {
        queryStatus(query)
        mutation.error?.let { error -> item { CampusNote(campusError(error)) } }
        query.value?.let { result ->
            val account = result.account
            item { Text(CampusStr.accountInformation(), style = NexioTheme.textStyles.title3) }
            item {
                CampusMetricGrid(listOf(
                    CampusMetric(CampusStr.dataPlan(), account.value(CampusField.Type)),
                    CampusMetric(CampusStr.field(CampusField.Status),
                        if (account.value(CampusField.Status) == "1") CampusStr.active() else CampusStr.inactive()),
                    CampusMetric(CampusStr.timeUsed(), account.value(CampusField.Time)),
                    CampusMetric(CampusStr.field(CampusField.Traffic), account.value(CampusField.Traffic)),
                ))
            }
            item {
                val count = account.value(CampusField.Device).ifBlank { "–" }
                val bound = if (result.devicesAvailable) "${result.devices.size}/$count" else "–/$count"
                Text(CampusStr.boundDeviceCount(bound), style = NexioTheme.textStyles.title3,
                    modifier = Modifier.padding(top = 8.dp))
            }
            if (!result.devicesAvailable) item { CampusEmpty(CampusStr.devicesUnavailable()) }
            else if (result.devices.isEmpty()) item { CampusEmpty(CampusStr.noBoundDevices()) }
            items(result.devices.size) { index ->
                val device = result.devices[index]
                CampusDeviceCard(device, pendingMac == device.mac && mutation.loading, !mutation.loading) {
                    unbinding = device
                }
            }
            item {
                FlatTextButton(CampusStr.bind(), modifier = Modifier.fillMaxWidth(),
                    onClick = { router.navigate(AppRoute.Campus(CampusDestination.CarrierBinding)) })
            }
        }
    }
    val candidate = unbinding
    CampusConfirm(candidate != null, CampusStr.unbind(), CampusStr.unbindPrompt(), { unbinding = null }) {
        candidate?.let { device ->
            pendingMac = device.mac
            mutation.run {
                service.unbind(credentials, device.mac)
                query.run(keepData = true, load = load)
                showToast(CampusStr.completed())
            }
        }
    }
}

@Composable
private fun CampusDeviceCard(device: CampusDevice, busy: Boolean, enabled: Boolean, unbind: () -> Unit) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            CampusIcon(if (device.online) NexioIcons.Link else NexioIcons.Blocklist)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(device.mac.ifBlank { device.kind }, style = NexioTheme.textStyles.title4)
                CampusSupportingText(listOf(device.kind, device.ip).filter(String::isNotBlank).joinToString("  "))
                if (device.lastTime.isNotBlank()) CampusSupportingText(device.lastTime)
            }
            if (busy) CircularProgressIndicator(size = 20.dp)
            else FlatTextButton(CampusStr.unbind(), enabled = enabled, onClick = unbind)
        }
    }
}

private object CampusActionResults {
    val carrierChanges = MutableStateFlow(0)
    val repairChanges = MutableStateFlow(0)
}

@Composable
internal fun CampusCarrierPage(router: AppRouter, credentials: CampusCredentials) {
    val carriers = listOf(CampusCarrier.Telecom, CampusCarrier.Unicom, CampusCarrier.Mobile)
    val titles = listOf(CampusStr.telecom(), CampusStr.unicom(), CampusStr.mobile())
    val mutation = rememberCampusQuery<Unit>(credentials)
    var account by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    CampusTabbedPage(
        title = CampusStr.bind(), router = router, tabs = titles, swipeEnabled = !mutation.loading,
        onPageChanged = { account = ""; password = "" },
    ) { page, scroll ->
        CampusPageList(scroll, belowHeader = true) {
            item {
                TextField(account, { account = it }, Modifier.fillMaxWidth(), label = CampusStr.broadbandAccount(),
                    singleLine = true, enabled = !mutation.loading)
            }
            item {
                Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
                    SettingInputRow(CampusStr.broadbandPassword(), password, { password = it }, enabled = !mutation.loading,
                        masked = true)
                }
            }
            queryStatus(mutation)
            item {
                FlatTextButton(CampusStr.bind(), enabled = account.isNotBlank() && password.isNotBlank() && !mutation.loading,
                    modifier = Modifier.fillMaxWidth(), onClick = {
                        val carrier = carriers[page]
                        mutation.run {
                            CampusNetwork().bind(credentials, carrier, account.trim(), password)
                            password = ""
                            CampusServiceCache.invalidate(credentials, CampusServiceCache.network)
                            CampusActionResults.carrierChanges.value++
                            showToast(CampusStr.completed())
                        }
                    })
            }
        }
    }
}

@Composable
internal fun CampusRepairPage(router: AppRouter, credentials: CampusCredentials) {
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.repair)
    val change by CampusActionResults.repairChanges.collectAsState()
    val load: suspend () -> CampusRepairList = { CampusRepair.connect(credentials).list() }
    launchCampusQuery(query, change, keepData = true, load = load)
    CampusPage(CampusStr.repair(), router, onRefresh = { query.run(keepData = true, load = load) },
        action = CampusHeaderAction(NexioIcons.Add, "plus", CampusStr.repairNewTitle()) {
            router.navigate(AppRoute.Campus(CampusDestination.RepairNew))
        }) {
        queryStatus(query)
        query.value?.let { result ->
            if (result.records.isEmpty()) item { CampusEmpty(CampusStr.noRepairRecords()) }
            else item { CampusCenteredHint(CampusStr.tapRepairProgress()) }
            items(result.records.size) { index ->
                val record = result.records[index]
                CampusRepairCard(record, onClick = {
                    router.navigate(AppRoute.Campus(CampusDestination.RepairDetail, record.id))
                })
            }
        }
    }
}

@Composable
private fun CampusRepairCard(record: CampusRecord, onClick: () -> Unit) {
    val site = record.value(CampusField.Location)
    val address = record.value(CampusField.Address)
    val category = record.value(CampusField.Category)
    Card(onClick = onClick.takeIf { record.id.isNotBlank() }, modifier = Modifier.fillMaxWidth(),
        insideMargin = PaddingValues(16.dp), pressFeedbackType = PressFeedbackType.Sink) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween) {
            CampusBadge(record.value(CampusField.Status), NexioTheme.colorScheme.primary)
            CampusSupportingText(record.value(CampusField.Time))
        }
        Text(record.title, Modifier.padding(top = 8.dp, bottom = 4.dp), style = NexioTheme.textStyles.title4,
            maxLines = 1, overflow = TextOverflow.Ellipsis)
        CampusSupportingText(listOf(if (address.isBlank()) site else "$site ($address)", category)
            .filter(String::isNotBlank).joinToString("  "), maxLines = 1)
    }
}

private val repairAreas = listOf(
    CampusRepairChoice("CA3022C72BE3C729", "中心校区食堂"),
    CampusRepairChoice("1856BCF51E8042E8", "中心校区学生公寓"),
    CampusRepairChoice("2C94F4C8BC1A35CC", "中心校区公共楼宇"),
    CampusRepairChoice("DA39EB668BB1E597", "其他"),
    CampusRepairChoice("B32952CB508FBA5F", "东校区食堂"),
    CampusRepairChoice("7A9E6F5A5BF501A6", "东校区学生公寓"),
    CampusRepairChoice("5BEB2EFDC8C7C5E8", "东校区公共楼宇"),
)
private val repairItems = listOf(
    CampusRepairChoice("D00FB300AC27BB62", "工程类"),
    CampusRepairChoice("97DD9C231FE9BFAF", "水类"),
    CampusRepairChoice("DB5B5E53ECECEB5F", "电类"),
    CampusRepairChoice("07C8F6C95E5C479E", "木工类"),
    CampusRepairChoice("C071F972A90F3583", "空调类"),
    CampusRepairChoice("D8BFD3EA2D88680A", "电子门锁"),
    CampusRepairChoice("94CDAD719E648B58", "网络"),
    CampusRepairChoice("B49F4623369E56BD", "其他"),
    CampusRepairChoice("82BCA37174827C3E", "刷卡机"),
)

@Composable
internal fun CampusRepairFormPage(router: AppRouter, credentials: CampusCredentials, pickImage: CampusImagePicker?) {
    val session = rememberCampusQuery<CampusRepair>(credentials)
    val reporter = rememberCampusQuery<Pair<String, String>>(credentials)
    val submitted = rememberCampusQuery<String>(credentials)
    var area by remember { mutableStateOf<CampusRepairChoice?>(null) }
    var category by remember { mutableStateOf<CampusRepairChoice?>(null) }
    var address by remember { mutableStateOf("") }
    var issue by remember { mutableStateOf("") }
    var images by remember { mutableStateOf(emptyList<CampusRepairImage>()) }
    var picker by remember { mutableStateOf<CampusField?>(null) }

    val connect: suspend () -> CampusRepair = { CampusRepair.connect(credentials) }
    launchCampusQuery(session, load = connect)
    session.value?.let { service -> launchCampusQuery(reporter, service) { service.reporter() } }
    val service = session.value
    val person = reporter.value
    val busy = submitted.loading
    CampusPage(CampusStr.repairNewTitle(), router,
        onRefresh = { if (!busy) session.run(load = connect) }) {
        queryStatus(session)
        queryStatus(reporter)
        item {
            CampusRepairChoiceField(CampusStr.area(), area, !busy) { picker = CampusField.Location }
        }
        item {
            CampusRepairChoiceField(CampusStr.item(), category, !busy) { picker = CampusField.Category }
        }
        item {
            TextField(address, { address = it }, Modifier.widthIn(max = 220.dp).fillMaxWidth(),
                label = CampusStr.addressDetail(), enabled = !busy, singleLine = true)
        }
        item {
            TextField(issue, { issue = it }, Modifier.fillMaxWidth(), label = CampusStr.repairIssue(),
                enabled = !busy, minLines = 3)
        }
        if (pickImage != null) item {
            CampusRepairImages(images, !busy, add = {
                pickImage { image -> if (image != null && images.size < 9) images = images + image }
            }, remove = { index -> images = images.filterIndexed { i, _ -> i != index } })
        }
        item {
            FlatTextButton(CampusStr.report(), modifier = Modifier.fillMaxWidth(), enabled = !busy &&
                service != null && person != null && area != null && category != null && issue.isNotBlank(),
                onClick = {
                    val site = area ?: return@FlatTextButton
                    val item = category ?: return@FlatTextButton
                    val user = person ?: return@FlatTextButton
                    if (user.first.isBlank() || user.second.isBlank()) {
                        showToast(CampusStr.repairContactUnavailable())
                        return@FlatTextButton
                    }
                    val client = service ?: return@FlatTextButton
                    submitted.run {
                        val id = client.submit(CampusRepairForm(site, item, address.trim(), issue.trim(),
                            user.second, user.first, "", images))
                        CampusServiceCache.invalidate(credentials, CampusServiceCache.repair)
                        CampusActionResults.repairChanges.value++
                        showToast(CampusStr.completed())
                        router.popBack()
                        id
                    }
                })
        }
        queryStatus(submitted)
    }
    if (picker == CampusField.Location) {
        CampusRepairPicker(CampusStr.area(), repairAreas, area, { picker = null }) { area = it; picker = null }
    }
    if (picker == CampusField.Category) {
        CampusRepairPicker(CampusStr.item(), repairItems, category, { picker = null }) { category = it; picker = null }
    }
}

@Composable
private fun CampusRepairChoiceField(
    label: String, choice: CampusRepairChoice?, enabled: Boolean, onClick: () -> Unit,
) {
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(0.dp)) {
        ArrowPreference(label, summary = choice?.label ?: CampusStr.chooseOption(), enabled = enabled, onClick = onClick)
    }
}

@Composable
private fun CampusRepairPicker(
    title: String, options: List<CampusRepairChoice>, selected: CampusRepairChoice?, close: () -> Unit,
    onConfirm: (CampusRepairChoice) -> Unit,
) {
    var index by remember(selected) { mutableStateOf(selected?.let(options::indexOf)?.coerceAtLeast(0) ?: 0) }
    BlurBottomSheet(show = true, title = title, sheetMaxWidth = 560.dp, onDismissRequest = close) {
        Column(
            Modifier.fillMaxWidth().padding(start = 16.dp, top = 76.dp, end = 16.dp, bottom = 12.dp)
                .sheetContentBottomInset(isTablet = false, phoneExtra = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            NumberPicker(index, { index = it }, Modifier.fillMaxWidth(), range = options.indices,
                label = { options[it].label }, textStyle = NexioTheme.textStyles.title4)
            FlatTextButton(CampusStr.confirm(), modifier = Modifier.fillMaxWidth(), onClick = { onConfirm(options[index]) })
        }
    }
}

@Composable
@OptIn(ExperimentalLayoutApi::class)
private fun CampusRepairImages(images: List<CampusRepairImage>, enabled: Boolean, add: () -> Unit, remove: (Int) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        images.forEachIndexed { index, image ->
            val bitmap = rememberCampusBitmap(image.bytes)
            Box(Modifier.size(78.dp).clip(RoundedCornerShape(10.dp)).background(NexioTheme.colorScheme.secondaryContainer)) {
                bitmap?.let { Image(it, CampusStr.photos(), Modifier.fillMaxSize(), contentScale = ContentScale.Crop) }
                if (enabled) {
                    Box(Modifier.align(Alignment.TopEnd).size(30.dp).clip(CircleShape)
                        .background(NexioTheme.colorScheme.surface).clickable(onClickLabel = CampusStr.removePhoto()) { remove(index) },
                        contentAlignment = Alignment.Center) {
                        CampusIcon(NexioIcons.Remove, Modifier.size(18.dp))
                    }
                }
            }
        }
        if (images.size < 9) Card(onClick = add.takeIf { enabled }, modifier = Modifier.size(78.dp),
            insideMargin = PaddingValues(0.dp), pressFeedbackType = PressFeedbackType.Sink) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Image(NexioIcons.AddCircle, CampusStr.addPhoto(), Modifier.size(26.dp))
            }
        }
    }
}

@Composable
internal fun CampusRepairDetailPage(
    router: AppRouter,
    credentials: CampusCredentials,
    id: String?,
    savePhoto: CampusPhotoSaver?,
) {
    val query = rememberCachedCampusQuery(credentials, id?.let(CampusServiceCache::repairDetail))
    var preview by remember { mutableStateOf<String?>(null) }
    val load: suspend () -> CampusRepairDetails = { CampusRepair.connect(credentials).detail(requireNotNull(id)) }
    if (!id.isNullOrBlank()) launchCampusQuery(query, load = load)
    CampusPage(CampusStr.repairProgress(), router,
        onRefresh = if (id.isNullOrBlank()) null else ({ query.run(keepData = true, load = load) })) {
        queryStatus(query)
        if (id.isNullOrBlank()) item { CampusEmpty(CampusStr.noRepairSteps()) }
        query.value?.let { detail ->
            item {
                Box(Modifier.fillMaxWidth().padding(vertical = 8.dp), contentAlignment = Alignment.Center) {
                    Text(detail.record.title, style = NexioTheme.textStyles.title3)
                }
            }
            if (detail.progress.isEmpty()) item { CampusEmpty(CampusStr.noRepairSteps()) }
            else items(detail.progress.size) { index ->
                CampusRepairTimelineStep(detail.progress[index], index == 0, index == detail.progress.lastIndex)
            }
            if (detail.imageUrls.isNotEmpty()) item {
                CampusRepairAttachments(detail.imageUrls) { preview = it }
            }
        }
    }
    preview?.let { CampusPhotoPreview(it, { preview = null }, savePhoto) }
}

@Composable
private fun CampusRepairTimelineStep(step: CampusRecord, first: Boolean, last: Boolean) {
    val colors = NexioTheme.colorScheme
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(Modifier.width(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.padding(top = 6.dp).size(10.dp).clip(CircleShape)
                .background(if (first) colors.primary else colors.secondaryContainer))
            if (!last) Spacer(Modifier.width(1.dp).weight(1f).background(colors.dividerLine))
        }
        Column(Modifier.weight(1f).padding(bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween) {
                CampusBadge(step.title, if (first) colors.primary else colors.onSurfaceVariantSummary)
                CampusSupportingText(step.value(CampusField.Time))
            }
            val note = listOf(step.value(CampusField.Person), step.value(CampusField.Note))
                .filter(String::isNotBlank).joinToString(" · ")
            if (note.isNotEmpty()) CampusSupportingText(note)
        }
    }
}

@Composable
@OptIn(ExperimentalLayoutApi::class)
private fun CampusRepairAttachments(links: List<String>, open: (String) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        links.forEach { url ->
            val image = rememberCampusRemotePhoto(url)
            Box(Modifier.size(80.dp).clip(RoundedCornerShape(8.dp))
                .background(NexioTheme.colorScheme.secondaryContainer)
                .clickable(onClickLabel = CampusStr.photos()) { open(url) }, contentAlignment = Alignment.Center) {
                if (image == null) CampusIcon(NexioIcons.Image)
                else Image(image, CampusStr.photos(), Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            }
        }
    }
}

internal typealias CampusPhotoSaver = suspend (ImageBitmap) -> Boolean

@Composable
private fun CampusPhotoPreview(url: String, dismiss: () -> Unit, savePhoto: CampusPhotoSaver?) {
    val bitmap = rememberCampusRemotePhoto(url)
    val save = rememberCampusQuery<Boolean>(url)
    val uriHandler = LocalUriHandler.current
    var zoom by remember(url) { mutableStateOf(1f) }
    var offset by remember(url) { mutableStateOf(Offset.Zero) }
    val transform = rememberTransformableState { scale: Float, pan: Offset, _: Float ->
        zoom = (zoom * scale).coerceIn(1f, 5f)
        offset = if (zoom == 1f) Offset.Zero else offset + pan
    }
    OverlayDialog(show = true, title = CampusStr.photos(), onDismissRequest = dismiss) {
        val image = bitmap
        if (image != null) {
            Box(Modifier.fillMaxWidth().heightIn(max = 460.dp).clip(RoundedCornerShape(8.dp)).transformable(transform)) {
                Image(image, CampusStr.photos(), Modifier.fillMaxWidth().graphicsLayer {
                    scaleX = zoom
                    scaleY = zoom
                    translationX = offset.x
                    translationY = offset.y
                }, contentScale = ContentScale.Fit)
            }
        }
        if (image != null && savePhoto != null) {
            FlatTextButton(CampusStr.savePhoto(), modifier = Modifier.fillMaxWidth(), enabled = !save.loading, onClick = {
                save.run {
                    val saved = savePhoto(image)
                    showToast(if (saved) CampusStr.completed() else CampusStr.photoFailed())
                    saved
                }
            })
        } else {
            FlatTextButton(CampusStr.openPhoto(), modifier = Modifier.fillMaxWidth(),
                onClick = { runCatching { uriHandler.openUri(url) }.onFailure { showToast(CampusStr.photoFailed()) } })
        }
    }
}

@Composable
private fun rememberCampusBitmap(bytes: ByteArray): ImageBitmap? {
    var bitmap by remember(bytes) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(bytes) { bitmap = withContext(ioDispatcher) { decodeImageBitmapPng(bytes) } }
    return bitmap
}

@Composable
private fun rememberCampusRemotePhoto(url: String): ImageBitmap? {
    val query = rememberCampusQuery<ImageBitmap?>(url)
    launchCampusQuery(query) {
        if (!url.startsWith("https://") && !url.startsWith("http://")) return@launchCampusQuery null
        val reply = createHttpService(HttpTimeouts(6, 8, 16)).get(url, maxBytes = 8L * 1024 * 1024)
        if (!reply.isSuccessful || reply.truncated) null
        else withContext(ioDispatcher) { decodeImageBitmapPng(reply.bytes) }
    }
    return query.value
}

@Composable
internal fun CampusEvaluationPage(router: AppRouter, credentials: CampusCredentials) {
    val service = remember { CampusEvaluation() }
    val query = rememberCachedCampusQuery(credentials, CampusServiceCache.evaluation)
    val submit = rememberCampusQuery<CampusEvaluationResult>(credentials)
    var confirm by remember { mutableStateOf(false) }
    val load: suspend () -> List<CampusEvaluationTask> = { service.status(credentials) }
    launchCampusQuery(query, load = load)
    CampusPage(CampusStr.evaluation(), router, onRefresh = { if (!submit.loading) query.run(keepData = true, load = load) }) {
        queryStatus(query)
        submit.error?.let { error -> item { CampusNote(campusError(error)) } }
        query.value?.let { tasks ->
            val sorted = tasks.sortedWith(compareByDescending<CampusEvaluationTask> { it.open }.thenByDescending { it.start })
            if (sorted.isEmpty()) item { CampusEmpty(CampusStr.noEvaluations()) }
            items(sorted.size) { index ->
                CampusEvaluationCard(sorted[index], submit.loading, evaluate = { confirm = true })
            }
        }
    }
    CampusConfirm(confirm, CampusStr.autoEvaluate(), CampusStr.evaluatePrompt(), { confirm = false }) {
        submit.run {
            val result = service.submitAll(credentials)
            query.run(keepData = true, load = load)
            showToast(CampusStr.submitted() + " " + CampusStr.courseCount(result.submitted))
            result
        }
    }
}

@Composable
private fun CampusEvaluationCard(task: CampusEvaluationTask, busy: Boolean, evaluate: () -> Unit) {
    var expanded by remember(task.title) { mutableStateOf(false) }
    val visible = if (expanded) task.courses else task.courses.take(5)
    val completed = task.courses.count { it.submitted }
    val colors = NexioTheme.colorScheme
    Card(Modifier.fillMaxWidth(), insideMargin = PaddingValues(16.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            CampusBadge("${if (task.open) CampusStr.open() else CampusStr.closed()} $completed/${task.courses.size}",
                if (task.open) colors.primary else colors.onSurfaceVariantSummary)
            CampusSupportingText(listOf(task.start.take(10), task.end.take(10)).filter(String::isNotBlank).joinToString(" ~ "))
        }
        Text(task.title, Modifier.padding(top = 8.dp, bottom = 8.dp), style = NexioTheme.textStyles.title4,
            maxLines = 1, overflow = TextOverflow.Ellipsis)
        visible.forEach { course ->
            Row(Modifier.padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CampusIcon(if (course.submitted) NexioIcons.Ok else NexioIcons.MoreCircle, Modifier.size(15.dp))
                Text(if (course.teacher.isBlank()) course.title else "${course.title} (${course.teacher})",
                    style = NexioTheme.textStyles.body1, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        if (task.courses.size > 5) {
            Row(
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button) { expanded = !expanded }
                    .heightIn(min = 32.dp)
                    .padding(horizontal = 4.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = if (expanded) CampusStr.collapseCourses() else CampusStr.expandCourses(task.courses.size - 5),
                    style = NexioTheme.textStyles.body2,
                    color = colors.primary,
                    fontWeight = FontWeight.Medium,
                )
                CampusIcon(
                    NexioIcons.ChevronForward,
                    Modifier.size(14.dp).graphicsLayer { rotationZ = if (expanded) -90f else 90f },
                )
            }
        }
        if (task.open) {
            FlatTextButton(if (completed < task.courses.size) CampusStr.evaluateTask() else CampusStr.taskEvaluated(),
                modifier = Modifier.fillMaxWidth().padding(top = 8.dp), enabled = !busy && completed < task.courses.size,
                onClick = evaluate)
        }
    }
}
