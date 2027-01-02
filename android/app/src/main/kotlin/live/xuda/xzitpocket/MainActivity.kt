package live.xuda.xzitpocket

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.InputDevice
import android.view.MotionEvent
import android.view.RoundedCorner
import android.widget.Toast
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.core.view.HapticFeedbackConstantsCompat
import androidx.core.view.ViewCompat
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.AndroidTouchProcessor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import live.xuda.xzitpocket.wearable.BandLink
import live.xuda.xzitpocket.wearable.WatchLink
import live.xuda.xzitpocket.wearable.WearableLink
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private val watch by lazy { WatchLink(this) }
    private lateinit var band: BandLink
    private val weather = WeatherLocation(this)
    private val calendar by lazy { SystemCalendar(applicationContext) }
    private val worker = Executors.newSingleThreadExecutor()
    private val incoming by lazy { IncomingSchedule(packageName) }
    private var mcpActive = false
    private var pageReady = false
    private val backupFolder by lazy { BackupFolder(applicationContext) }
    private val store by lazy { LocalStore(applicationContext) }
    private lateinit var snapshots: SnapshotReader
    private var picker: MethodChannel.Result? = null
    private var afterDocumentFocus: (() -> Unit)? = null
    private var permission: MethodChannel.Result? = null
    private var exportData: ByteArray? = null
    private lateinit var channel: MethodChannel

    private val secrets by lazy { SecretStore(applicationContext) }
    private val updates by lazy { AppUpdates(applicationContext) }
    private val recents by lazy { TaskVisibility(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Overlap the first SQLite read with Flutter engine startup.
        snapshots = SnapshotReader(worker) { store.load(it) }
        super.onCreate(savedInstanceState)
        alignFingerInput()
    }

    // FlutterView requests unbuffered dispatch on every touch. Let Android
    // batch finger moves for vsync, keeping Flutter's normal packet format.
    // Flutter's gesture arena and semantics own clicks. This listener only
    // forwards raw events to the same processor as FlutterView.
    @SuppressLint("ClickableViewAccessibility")
    private fun alignFingerInput() {
        val view = checkNotNull(findViewById<FlutterView>(FLUTTER_VIEW_ID))
        val input = AndroidTouchProcessor(checkNotNull(flutterEngine).renderer, false)
        var batch = false
        view.setOnTouchListener { _, event ->
            if (event.actionMasked == MotionEvent.ACTION_DOWN) {
                batch = event.isFromSource(InputDevice.SOURCE_TOUCHSCREEN) &&
                    event.getToolType(0) == MotionEvent.TOOL_TYPE_FINGER &&
                    view.display.refreshRate < 90f
            }
            batch && input.onTouchEvent(event)
        }
    }

    override fun onResume() {
        super.onResume()
        recents.restore()
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger
        val events = MethodChannel(messenger, "live.xuda.xzitpocket/band")
        band = BandLink(applicationContext, lifecycleScope) { sent, count ->
            events.invokeMethod("progress", listOf(sent, count))
        }
        channel = MethodChannel(messenger, "live.xuda.xzitpocket/device")
        channel.setMethodCallHandler(::handle)
    }

    private fun <T> async(
        result: MethodChannel.Result,
        deliver: (T) -> Unit = { result.success(it) },
        block: () -> T,
    ) {
        worker.execute {
            try {
                val value = block()
                runOnUiThread { deliver(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("IO", e.localizedMessage, null) }
            }
        }
    }

    private fun wearable(call: MethodCall): WearableLink =
        if (call.argument<Boolean>("band") == true) band else watch

    // Android 12 reports the four physical radii separately. When not
    // fullscreen, a window corner need not coincide with the panel edge.
    private fun windowCorners(): IntArray? {
        if (Build.VERSION.SDK_INT < 31) return null
        val window = windowManager.currentWindowMetrics
        val full = windowManager.maximumWindowMetrics.bounds
        val bounds = window.bounds
        if (bounds.width() < full.width() * .95f || bounds.height() < full.height() * .95f) return null
        val insets = window.windowInsets
        fun radius(corner: Int) = insets.getRoundedCorner(corner)?.radius ?: 0
        return intArrayOf(
            radius(RoundedCorner.POSITION_TOP_LEFT),
            radius(RoundedCorner.POSITION_TOP_RIGHT),
            radius(RoundedCorner.POSITION_BOTTOM_RIGHT),
            radius(RoundedCorner.POSITION_BOTTOM_LEFT),
        ).takeIf { corners -> corners.any { it > 0 } }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "confirmHaptic" -> {
                    // CONFIRM with AndroidX's virtual-key fallback before API 30.
                    ViewCompat.performHapticFeedback(window.decorView, HapticFeedbackConstantsCompat.CONFIRM)
                    result.success(null)
                }
                "toast" -> {
                    val duration = if (call.argument<Boolean>("longDuration") == true) {
                        Toast.LENGTH_LONG
                    } else {
                        Toast.LENGTH_SHORT
                    }
                    Toast.makeText(this, call.argument<String>("message"), duration).show()
                    result.success(null)
                }
                "hideFromRecents" -> result.success(recents.access(call.arguments as? Boolean))
                "weatherLocation" -> weather.request(result)
                "calendarPermission" -> {
                    val missing = calendar.missing()
                    if (missing.isEmpty()) result.success(true)
                    else if (permission == null) {
                        permission = result
                        requestPermissions(missing.toTypedArray(), 50)
                    } else result.error("BUSY", "正在申请权限", null)
                }
                "calendarSync" -> async(result) { calendar.replace(call.arguments as String) }
                "watchDiscover" -> wearable(call).discover(result)
                "watchSend" ->
                    wearable(call).send(
                        requireNotNull(call.argument("id")),
                        requireNotNull(call.argument("data")),
                        result,
                    )
                "watchCancel" -> {
                    wearable(call).cancel()
                    result.success(null)
                }
                "mcpForeground" -> {
                    val enabled = call.arguments == true
                    McpForeground.set(this, enabled)
                    mcpActive = enabled
                    result.success(null)
                }
                "readSecret" -> async(result) { secrets.read(call.arguments as String) }
                "writeSecret" -> async(result) {
                    secrets.write(requireNotNull(call.argument("name")), call.argument("value"))
                    null
                }
                "sealAi", "openAi" -> async(result) {
                    val key = requireNotNull(call.argument<ByteArray>("key"))
                    val iv = requireNotNull(call.argument<ByteArray>("iv"))
                    val data = requireNotNull(call.argument<ByteArray>("data"))
                    if (call.method == "sealAi") {
                        AiEnvelope.seal(requireNotNull(call.argument("publicKey")), key, iv, data)
                    } else AiEnvelope.open(key, iv, data)
                }
                "profile" -> async(result) { AppProfile.read(applicationContext) }
                "updateInfo" -> async(result) { updates.info() }
                "updateStore" -> {
                    startActivity(updates.storeIntent())
                    result.success(true)
                }
                "verifyUpdate", "installUpdate" -> lifecycleScope.launch {
                    val data = call.arguments as Map<*, *>
                    try {
                        if (call.method == "verifyUpdate") {
                            result.success(withContext(Dispatchers.IO) { updates.verify(data) != null })
                        } else {
                            val (status, intent) = withContext(Dispatchers.IO) { updates.installer(data) }
                            if (intent != null) startActivity(intent)
                            result.success(status)
                        }
                    } catch (e: Exception) {
                        result.error("UPDATE", e.localizedMessage, null)
                    }
                }
                "openLink" -> {
                    val link = android.net.Uri.parse(call.arguments as String)
                    require(link.scheme == "https" && !link.host.isNullOrBlank() && link.userInfo == null)
                    startActivity(Intent(Intent.ACTION_VIEW, link).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(true)
                }
                "chineseRanks" -> async(result) { chineseRanks(call.arguments<List<String>>().orEmpty()) }
                "files" -> result.success(filesDir.absolutePath)
                "load" -> snapshots.load(call.arguments == true).whenComplete { snapshot, error ->
                    if (error == null) result.success(snapshot)
                    else result.error("IO", error.localizedMessage, null)
                }
                "save" -> {
                    snapshots.invalidate()
                    async(result) {
                        store.save(call.arguments as String)
                        null
                    }
                }
                "initialPage" -> {
                    pageReady = true
                    result.success(launchTarget(intent))
                }
                "takeScheduleDocument" -> {
                    val uri = incoming.take() ?: return result.success(null)
                    lifecycleScope.launch {
                        try {
                            val text = withContext(Dispatchers.IO) { readIncomingSchedule(uri) }
                            deliverDocument(result, text)
                        } catch (_: Exception) {
                            result.error("IO", "Cannot read shared schedule", null)
                        }
                    }
                }
                "refresh" ->
                    async(result) {
                        Planner.save(applicationContext, call.arguments as String)
                        null
                    }
                "repostLive" ->
                    async(result) {
                        CourseNotifications.repostLive(
                            applicationContext,
                            JSONObject(call.arguments as? Map<*, *> ?: emptyMap<String, String>()),
                        )
                    }
                "testReminder" ->
                    async(result) {
                        Planner.test(
                            applicationContext,
                            JSONObject(call.arguments as? Map<*, *> ?: emptyMap<String, String>()),
                        )
                    }
                "courseAccess" ->
                    async(result) {
                        CourseProvider.access(applicationContext, call.arguments as? Boolean)
                    }
                "addWidget" ->
                    result.success(CourseWidgets.pin(this, (call.arguments as Number).toInt()))
                "status" -> async(result) { ReminderAccess.status(applicationContext) }
                "windowCorners" -> result.success(windowCorners())
                "androidApi" -> result.success(Build.VERSION.SDK_INT)
                "permission" -> {
                    startActivity(ReminderAccess.page(this, call.arguments as String))
                    result.success(null)
                }
                "share",
                "shareLog" ->
                    async<Intent>(
                        result,
                        deliver = { send ->
                            startActivity(Intent.createChooser(send, null))
                            result.success(null)
                        },
                    ) {
                        if (call.method == "shareLog") {
                            ShareProvider.diagnostic(applicationContext, call.arguments as ByteArray)
                        } else {
                            ShareProvider.card(
                                applicationContext,
                                requireNotNull(call.argument("text")),
                                requireNotNull(call.argument("image")),
                            )
                        }
                    }
                "backupFolder" -> {
                    if (call.argument<String>("action") == "choose") {
                        if (picker != null) return result.error("BUSY", "文件选择器已打开", null)
                        picker = result
                        startActivityForResult(BackupFolder.picker(), 44)
                    } else {
                        async(result) { backupFolder.handle(call) }
                    }
                }
                "pickImage",
                "readText",
                "exportFile" -> {
                    if (picker != null) return result.error("BUSY", "文件选择器已打开", null)
                    val save = call.method == "exportFile"
                    val photo = call.method == "pickImage"
                    if (photo && call.arguments != true) {
                        val request = PickVisualMediaRequest(PickVisualMedia.ImageOnly)
                        picker = result
                        startActivityForResult(PickVisualMedia().createIntent(this, request), 42)
                        return
                    }
                    val name = if (save) call.argument<String>("name") else null
                    val select =
                        Intent(
                                if (save) Intent.ACTION_CREATE_DOCUMENT
                                else Intent.ACTION_OPEN_DOCUMENT
                            )
                            .addCategory(Intent.CATEGORY_OPENABLE)
                    select.type =
                        when {
                            photo -> "image/*"
                            !save -> "*/*"
                            name?.endsWith(".png") == true -> "image/png"
                            name?.endsWith(".ics") == true -> "text/calendar"
                            name?.endsWith(".txt") == true -> "text/plain"
                            else -> "application/json"
                        }
                    if (save) {
                        select.putExtra(Intent.EXTRA_TITLE, name)
                        exportData = call.argument("bytes")
                    }
                    picker = result
                    startActivityForResult(select, if (save) 41 else if (photo) 42 else 43)
                }
                "notifications" -> {
                    if (
                        Build.VERSION.SDK_INT < 33 ||
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                                PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(true)
                    } else if (permission == null) {
                        permission = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 49)
                    } else result.success(false)
                }
                "monet" ->
                    if (Build.VERSION.SDK_INT >= 31) {
                        result.success(
                            mapOf(
                                "light" to SystemPalette(this, false).colors,
                                "dark" to SystemPalette(this, true).colors,
                            )
                        )
                    } else result.success(null)
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            if (picker === result) {
                picker = null
                exportData = null
            }
            if (permission === result) permission = null
            result.error("ACTION", e.localizedMessage, null)
        }
    }

    private fun launchTarget(intent: Intent): String? {
        if (intent.action == NotificationManager.ACTION_AUTOMATIC_ZEN_RULE) {
            setIntent(Intent(this, MainActivity::class.java))
            return "classFocus"
        }
        if (incoming.offer(intent)) {
            setIntent(Intent(this, MainActivity::class.java))
            return "scheduleDocument"
        }
        return intent.getStringExtra("target")?.takeUnless { it == "scheduleDocument" }
            .also { intent.removeExtra("target") }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (pageReady) launchTarget(intent)?.let { channel.invokeMethod("openPage", it) }
    }

    override fun onRequestPermissionsResult(
        code: Int,
        permissions: Array<out String>,
        results: IntArray,
    ) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == WeatherLocation.REQUEST) weather.locate()
        if (code == WatchLink.REQUEST) watch.onPermissionResult()
        if (code == 50) {
            permission?.success(calendar.missing().isEmpty())
            permission = null
        }
        if (code == 49) {
            permission?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            permission = null
        }
    }

    // A cold open and a system picker can both finish reading before the
    // window has a working input connection. Reuse the real focus signal.
    private fun deliverDocument(reply: MethodChannel.Result, value: Any) {
        if (hasWindowFocus()) reply.success(value)
        else afterDocumentFocus = { reply.success(value) }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) return
        val deliver = afterDocumentFocus ?: return
        afterDocumentFocus = null
        window.decorView.post { deliver() }
    }

    override fun onActivityResult(code: Int, status: Int, data: Intent?) {
        super.onActivityResult(code, status, data)
        if (code !in 41..44) return
        val reply = picker ?: return
        val bytes = exportData
        picker = null
        exportData = null
        val uri = data?.data
        if (status != RESULT_OK || uri == null) {
            reply.success(null)
            return
        }
        async<Any>(reply, deliver = { value ->
            if (code == 43) deliverDocument(reply, value) else reply.success(value)
        }) {
            when (code) {
                41 -> {
                    val out = requireNotNull(contentResolver.openOutputStream(uri, "wt"))
                    out.use { it.write(requireNotNull(bytes)) }
                    true
                }
                44 -> backupFolder.select(uri, data.flags)
                42 -> contentResolver.boundedRead(uri, 24 * 1024 * 1024)
                else -> contentResolver.readScheduleText(uri)
            }
        }
    }

    override fun onDestroy() {
        afterDocumentFocus = null
        if (mcpActive) McpForeground.set(this, false)
        weather.cancel()
        watch.cancel()
        worker.execute { store.close() }
        worker.shutdown()
        super.onDestroy()
    }
}
