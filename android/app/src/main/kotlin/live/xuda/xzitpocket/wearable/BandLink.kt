package live.xuda.xzitpocket.wearable

import android.content.Context
import android.content.pm.PackageManager
import com.xiaomi.xms.wearable.Wearable
import com.xiaomi.xms.wearable.auth.Permission
import com.xiaomi.xms.wearable.exception.AppNotInstalledException
import com.xiaomi.xms.wearable.exception.DeviceDisconnectedException
import com.xiaomi.xms.wearable.exception.PermissionDeniedException
import com.xiaomi.xms.wearable.exception.SignatureVerifyFailedException
import com.xiaomi.xms.wearable.tasks.Task
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout

/** One foreground operation. No process-wide subscriptions or background sync. */
internal class BandLink(
    private val app: Context,
    private val scope: CoroutineScope,
    private val progress: (Int, Int) -> Unit,
) : WearableLink {
    private var pending: Job? = null

    override fun discover(reply: MethodChannel.Result) {
        if (!hasCompanion()) {
            reply.error("WATCH", "请先安装小米运动健康并连接手环", null)
            return
        }
        run(reply, "无法获取手环，请检查小米运动健康的连接和授权") {
            Wearable.getNodeApi(app).connectedNodes.await().map {
                mapOf("id" to it.id, "name" to it.name.orEmpty().ifBlank { "Xiaomi" })
            }
        }
    }

    override fun send(id: String, payload: ByteArray, reply: MethodChannel.Result) =
        run(reply, "发送失败，请在手环上打开配套的课程表后重试") {
            val auth = Wearable.getAuthApi(app)
            val manager = Permission.DEVICE_MANAGER
            val allowed = try {
                auth.checkPermissions(id, arrayOf(manager)).await().firstOrNull() == true
            } catch (_: PermissionDeniedException) {
                false
            } catch (_: AppNotInstalledException) {
                // Mi Fitness can still be binding during the initial query.
                false
            }
            if (!allowed) {
                // Permission instances returned through Binder have different identities.
                val grants = auth.requestPermission(id, manager).await()
                if (grants.none { it.name.equals(manager.name, ignoreCase = true) }) {
                    throw SecurityException()
                }
            }
            val messages = withContext(Dispatchers.Default) { BandFrames.encode(payload) }
            val uri = "hap://app/${app.packageName}/pages/index"
            val api = Wearable.getMessageApi(app)
            sendBandFrames(
                messages,
                open = { Wearable.getNodeApi(app).launchWearApp(id, uri).await() },
                send = { api.sendMessage(id, it).await() },
                progress = progress,
            )
            // XMS reports submission only, unlike the GATT write acknowledgments.
            true
        }

    override fun cancel() {
        pending?.cancel()
    }

    private fun hasCompanion() =
        listOf("com.xiaomi.wearable", "com.mi.health").any {
            try {
                app.packageManager.getApplicationInfo(it, 0).enabled
            } catch (_: PackageManager.NameNotFoundException) {
                false
            }
        }

    private fun run(reply: MethodChannel.Result, failure: String, action: suspend () -> Any) {
        if (pending?.isActive == true) return reply.error("BUSY", null, null)
        pending = scope.launch {
            try {
                reply.success(withTimeout(60_000) { action() })
            } catch (_: TimeoutCancellationException) {
                reply.error("WATCH", failure, null)
            } catch (e: CancellationException) {
                reply.success(null)
                throw e
            } catch (e: Exception) {
                reply.error("WATCH", e.bandError() ?: failure, null)
            }
        }
    }
}

internal suspend fun sendBandFrames(
    frames: List<ByteArray>,
    open: suspend () -> Unit,
    send: suspend (ByteArray) -> Unit,
    progress: (Int, Int) -> Unit,
) {
    if (frames.size > 1) progress(0, frames.size)
    for ((i, frame) in frames.withIndex()) {
        // Only the first frame may race the receiver's page startup.
        if (i == 0) submitToBand(open) { send(frame) } else send(frame)
        if (frames.size > 1) progress(i + 1, frames.size)
    }
}

internal suspend fun submitToBand(open: suspend () -> Unit, send: suspend () -> Unit) {
    open()
    try {
        send()
    } catch (e: Exception) {
        if (e is CancellationException || e.bandError() != null) throw e
        // Vela opens the message channel when the watch page mounts.
        delay(900)
        send()
    }
}

private fun Exception.bandError(): String? =
    when (this) {
        is PermissionDeniedException, is SecurityException -> "请在小米运动健康中允许管理手环"
        is SignatureVerifyFailedException, is AppNotInstalledException -> "请在手环上安装与本应用配套的课程表"
        is DeviceDisconnectedException -> "请先安装小米运动健康并连接手环"
        else -> null
    }

private suspend fun <T> Task<T>.await(): T =
    suspendCancellableCoroutine { waiting ->
        addOnSuccessListener { waiting.resumeWith(Result.success(it)) }
        addOnFailureListener { waiting.resumeWith(Result.failure(it)) }
    }
