package live.xuda.xzitpocket

import android.content.ClipData
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

class ShareProvider : FileProvider() {
    companion object {
        fun card(context: Context, caption: String, image: ByteArray): Intent {
            val folder = File(context.cacheDir, "share-cards")
            folder.mkdirs()
            val before = System.currentTimeMillis() - 3_600_000L
            folder.listFiles()?.forEach { if (it.lastModified() < before) it.delete() }
            val file = File.createTempFile("schedule-", ".png", folder)
            file.writeBytes(image)
            val uri = getUriForFile(context, "${context.packageName}.share", file)
            return Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                clipData = ClipData.newUri(context.contentResolver, "Schedule", uri)
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TEXT, caption)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
    }
}
