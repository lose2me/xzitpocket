package live.xuda.xzitpocket

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.MethodCall
import java.io.ByteArrayOutputStream
import java.util.UUID

internal fun ContentResolver.boundedRead(uri: Uri, max: Int): ByteArray {
    require(uri.scheme == ContentResolver.SCHEME_CONTENT)
    val output = ByteArrayOutputStream()
    requireNotNull(openInputStream(uri)).use { input ->
        val buffer = ByteArray(16384)
        while (true) {
            val size = input.read(buffer)
            if (size < 0) break
            require(output.size() + size <= max) { "文件过大" }
            output.write(buffer, 0, size)
        }
    }
    return output.toByteArray()
}

internal interface BackupDirectory {
    fun files(): Map<String, Uri>
    fun save(name: String, bytes: ByteArray): Boolean
    fun remove(uri: Uri): Boolean
}

/** Runs on the device channel's serial I/O worker. Only the provider knows document IDs. */
internal class BackupFolder(private val context: Context) {
    private val resolver = context.contentResolver
    private val prefs = context.getSharedPreferences("backup.folder", Context.MODE_PRIVATE)
    private val current: Uri?
        get() = prefs.getString("uri", null)?.let(Uri::parse)

    private fun status(): Map<String, String> = buildMap {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) put("downloads", DownloadBackups.path)
        prefs.getString("id", null)?.let {
            put("id", it)
            put("label", requireNotNull(prefs.getString("label", null)))
        }
    }

    private fun root(tree: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    private fun label(uri: Uri): String {
        val fields = arrayOf(Document.COLUMN_DISPLAY_NAME)
        return requireNotNull(resolver.query(uri, fields, null, null, null)).use { rows ->
            check(rows.moveToFirst())
            rows.getString(0).also { require(!it.isNullOrBlank()) }
        }
    }

    private fun release(uri: Uri) {
        try {
            resolver.releasePersistableUriPermission(uri, ACCESS)
        } catch (_: SecurityException) {
            // Settings or the provider already revoked this grant.
        }
    }

    fun select(tree: Uri, flags: Int): Map<String, String> {
        require(tree.scheme == ContentResolver.SCHEME_CONTENT && DocumentsContract.isTreeUri(tree))
        require((flags and ACCESS) == ACCESS)
        val name = label(root(tree))
        val old = current
        resolver.takePersistableUriPermission(tree, ACCESS)
        try {
            check(
                prefs
                    .edit()
                    .putString("uri", tree.toString())
                    .putString("label", name)
                    .putString("id", UUID.randomUUID().toString())
                    .commit()
            )
        } catch (failure: Exception) {
            if (tree != old) release(tree)
            throw failure
        }
        if (old != null && old != tree) release(old)
        return status()
    }

    private inner class GrantedFolder(private val tree: Uri) : BackupDirectory {
        override fun files(): Map<String, Uri> {
            val result = mutableMapOf<String, Uri>()
            val duplicates = mutableSetOf<String>()
            val parent = DocumentsContract.getTreeDocumentId(tree)
            val rows = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent)
            val fields =
                arrayOf(
                    Document.COLUMN_DISPLAY_NAME,
                    Document.COLUMN_DOCUMENT_ID,
                    Document.COLUMN_MIME_TYPE,
                )
            requireNotNull(resolver.query(rows, fields, null, null, null)).use { cursor ->
                while (cursor.moveToNext()) {
                    val name = cursor.getString(0) ?: continue
                    val id = cursor.getString(1) ?: continue
                    if (
                        id == parent ||
                            cursor.getString(2) == Document.MIME_TYPE_DIR ||
                            !recognized(name)
                    )
                        continue
                    // Providers can expose multiple IDs with one display name. Never guess which to
                    // delete.
                    if (result.containsKey(name)) duplicates.add(name)
                    result[name] = DocumentsContract.buildDocumentUriUsingTree(tree, id)
                }
            }
            return result - duplicates
        }

        override fun save(name: String, bytes: ByteArray): Boolean {
            val created =
                requireNotNull(
                    DocumentsContract.createDocument(resolver, root(tree), "application/json", name)
                )
            try {
                check(label(created) == name)
                requireNotNull(resolver.openOutputStream(created, "wt")).use { it.write(bytes) }
            } catch (failure: Exception) {
                runCatching { DocumentsContract.deleteDocument(resolver, created) }
                throw failure
            }
            return true
        }

        override fun remove(uri: Uri) = DocumentsContract.deleteDocument(resolver, uri)
    }

    fun handle(call: MethodCall): Any {
        val action = call.argument<String>("action")
        if (action == "status") return status()
        val id = requireNotNull(call.argument<String>("id"))
        val directory =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && id == "downloads") {
                DownloadBackups(context)
            } else {
                require(prefs.getString("id", null) == id)
                val tree = requireNotNull(current)
                if (action == "forget") {
                    check(prefs.edit().clear().commit())
                    release(tree)
                    return true
                }
                GrantedFolder(tree)
            }
        if (action == "write") {
            val name = requireNotNull(call.argument<String>("name"))
            val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
            require(modern.matches(name) && bytes.size in 1..LIMIT)
            return directory.save(name, bytes)
        }
        val files = directory.files()
        if (action == "list") return files.keys.toList()
        val uri = requireNotNull(files[call.argument<String>("name")])
        return when (action) {
            "read" -> resolver.boundedRead(uri, LIMIT)
            "remove" -> directory.remove(uri)
            else -> throw IllegalArgumentException()
        }
    }

    companion object {
        private const val LIMIT = 8 * 1024 * 1024
        private const val ACCESS =
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

        fun picker(): Intent =
            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                .addFlags(
                    ACCESS or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                )

        private val modern = Regex("""backup_[0-9]{8}_[0-9]{6}(?:_[0-9a-z-]{1,40})?\.json""")
        private val legacy =
            Regex("""[^./\\\x00-\x1f][^/\\\x00-\x1f]{0,199}_[0-9]{8}_[0-9]{6}\.json""")

        internal fun recognized(name: String) = modern.matches(name) || legacy.matches(name)
    }
}
