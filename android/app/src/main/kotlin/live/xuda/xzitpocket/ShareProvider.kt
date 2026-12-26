package live.xuda.xzitpocket

import android.content.ClipData
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

class ShareProvider : FileProvider() {
    companion object {
        fun card(context: Context, caption: String, image: ByteArray): Intent =
            attachment(context, image, "schedule-", ".png", "image/png", caption)

        fun diagnostic(context: Context, bytes: ByteArray): Intent =
            attachment(context, bytes, "diagnostic-", ".txt", "text/plain", null)

        private fun attachment(
            context: Context,
            bytes: ByteArray,
            prefix: String,
            suffix: String,
            mime: String,
            caption: String?,
        ): Intent {
            val folder = File(context.cacheDir, "share-cards")
            folder.mkdirs()
            val before = System.currentTimeMillis() - 3_600_000L
            folder.listFiles()?.forEach { if (it.lastModified() < before) it.delete() }
            val file = File.createTempFile(prefix, suffix, folder)
            file.writeBytes(bytes)
            val uri = getUriForFile(context, "${context.packageName}.share", file)
            return Intent(Intent.ACTION_SEND).apply {
                type = mime
                clipData = ClipData.newUri(context.contentResolver, "Schedule", uri)
                putExtra(Intent.EXTRA_STREAM, uri)
                if (caption != null) putExtra(Intent.EXTRA_TEXT, caption)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
    }
}
