package live.xuda.xzitpocket

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Process
import androidx.core.content.IntentCompat

/** Keep only the URI while Flutter is starting or waiting for consent. */
internal class IncomingSchedule(private val packageName: String) {
    private var pending: Uri? = null

    fun offer(intent: Intent): Boolean {
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        if (intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION == 0) return false
        when (intent.type?.substringBefore(';')?.trim()?.lowercase()) {
            "application/json", "text/calendar" -> Unit
            else -> return false
        }
        val uri =
            when (intent.action) {
                Intent.ACTION_VIEW -> intent.data
                Intent.ACTION_SEND ->
                    IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
                        ?: intent.clipData?.takeIf { it.itemCount == 1 }?.getItemAt(0)?.uri
                else -> null
            } ?: return false
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return false
        val authority = uri.authority?.substringAfterLast('@') ?: return false
        if (authority == "$packageName.share" || authority == "$packageName.courses") return false
        pending = uri
        return true
    }

    fun take(): Uri? = pending.also { pending = null }
}

internal fun Context.readIncomingSchedule(uri: Uri): String {
    // A sender cannot grant read access just by setting an Intent flag.
    // Reject requests that would rely on our own provider permissions.
    val grant = checkUriPermission(
        uri, Process.myPid(), Process.myUid(), Intent.FLAG_GRANT_READ_URI_PERMISSION
    )
    require(grant == PackageManager.PERMISSION_GRANTED)
    return contentResolver.readScheduleText(uri)
}

internal fun ContentResolver.readScheduleText(uri: Uri): String =
    boundedRead(uri, 8 * 1024 * 1024).decodeToString(throwOnInvalidSequence = true)
