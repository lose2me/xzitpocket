package live.xuda.xzitpocket

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import android.provider.MediaStore.Downloads
import androidx.annotation.RequiresApi

/** Manual exports only. Restore checkpoints stay in private app storage. */
@RequiresApi(29)
internal class DownloadBackups(context: Context) : BackupDirectory {
    private val resolver = context.contentResolver
    private val owner = context.packageName
    private val collection = Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)

    override fun remove(uri: Uri) = resolver.delete(uri, null, null) == 1

    override fun files(): Map<String, Uri> {
        val columns = arrayOf(Downloads._ID, Downloads.DISPLAY_NAME)
        val filter =
            "${Downloads.RELATIVE_PATH} = ? AND ${Downloads.OWNER_PACKAGE_NAME} = ? " +
                "AND ${Downloads.IS_PENDING} = 0"
        val args = arrayOf("$path/", owner)
        return buildMap {
            requireNotNull(resolver.query(collection, columns, filter, args, null)).use { rows ->
                while (rows.moveToNext()) {
                    val name = rows.getString(1) ?: continue
                    if (BackupFolder.recognized(name)) {
                        put(name, ContentUris.withAppendedId(collection, rows.getLong(0)))
                    }
                }
            }
        }
    }

    override fun save(name: String, bytes: ByteArray): Boolean {
        val values = ContentValues().apply {
            put(Downloads.RELATIVE_PATH, "$path/")
            put(Downloads.DISPLAY_NAME, name)
            put(Downloads.MIME_TYPE, "application/json")
            put(Downloads.IS_PENDING, 1)
        }
        val uri = requireNotNull(resolver.insert(collection, values))
        try {
            requireNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
            values.clear()
            values.put(Downloads.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1)
            // MediaStore resolves collisions when it publishes the pending row.
            // Never replace that file or return a name the history cannot open.
            val fields = arrayOf(Downloads.DISPLAY_NAME)
            requireNotNull(resolver.query(uri, fields, null, null, null)).use { row ->
                check(row.moveToFirst() && row.getString(0) == name)
            }
        } catch (failure: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw failure
        }
        return true
    }

    companion object {
        // Keep the upstream spelling so users can re-authorize the same directory.
        val path = "${Environment.DIRECTORY_DOWNLOADS}/Neixo_Schedule"
    }
}
