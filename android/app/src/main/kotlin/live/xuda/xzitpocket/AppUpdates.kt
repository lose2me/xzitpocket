package live.xuda.xzitpocket

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.security.MessageDigest

/** No arbitrary paths or installer URIs cross the platform channel. */
@Suppress("DEPRECATION")
internal class AppUpdates(private val context: Context) {
    private val pm = context.packageManager
    private val id = context.packageName
    private val directory = File(context.cacheDir, "updates")
    private val flags = if (Build.VERSION.SDK_INT >= 28) {
        PackageManager.GET_SIGNING_CERTIFICATES
    } else {
        PackageManager.GET_SIGNATURES
    }

    fun info(): Map<String, Any> = mapOf(
        "version" to pm.getPackageInfo(id, 0).versionName.orEmpty(),
        "abis" to Build.SUPPORTED_ABIS.toList(),
        "directory" to directory.absolutePath,
        // A store install has a known distributor. A side-loaded build does
        // not imply that this package is listed in the OEM's store.
        "store" to (pm.getInstallerPackageName(id) in stores),
    )

    fun storeIntent(): Intent {
        val installer = pm.getInstallerPackageName(id)
        require(installer in stores)
        return Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$id")).setPackage(installer)
    }

    /** Only verified files are promoted. Revalidate on every install, including
     * a return from the unknown-source settings screen. */
    fun verify(data: Map<*, *>): File? {
        val tag = data["tag"] as? String
        val target = tag?.let {
            require(versionTag.matches(it))
            File(directory, "update-$it.apk")
        }
        if (data["clean"] == true) {
            directory.listFiles()?.forEach { file ->
                if (file != target && (partialName.matches(file.name) || archiveName.matches(file.name))) {
                    file.delete()
                }
            }
        }
        if (target == null) return null
        val partial = data["partial"] as? String
        val file = if (partial == null) target else {
            require(partialName.matches(partial))
            File(directory, partial)
        }
        if (!file.isFile) return null
        if (!valid(file, data)) {
            file.delete()
            return null
        }
        if (file != target && !file.renameTo(target)) return null
        return target
    }

    fun installer(data: Map<*, *>): Pair<String, Intent?> {
        val apk = verify(data) ?: return "invalid" to null
        if (!pm.canRequestPackageInstalls()) {
            return "permission" to Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$id"))
        }
        return "started" to installIntent(apk)
    }

    internal fun installIntent(apk: File): Intent {
        val uri = FileProvider.getUriForFile(context, "$id.share", apk)
        return Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }

    private fun valid(file: File, data: Map<*, *>): Boolean {
        val size = (data["size"] as? Number)?.toLong() ?: return false
        if (size !in 1..MAX_SIZE || size != file.length()) return false
        val digest = data["sha256"] as? String
        if (digest != null && digest != hash(file)) return false
        val candidate = pm.getPackageArchiveInfo(file.absolutePath, flags) ?: return false
        val installed = pm.getPackageInfo(id, flags)
        val version = candidate.versionName?.removePrefix("v")?.removePrefix("V")
            ?.substringBefore('-')?.substringBefore('+')
        val signatures = installed.signers
        return candidate.packageName == id && version != null && version == data["version"] &&
            candidate.code > installed.code && signatures.isNotEmpty() && candidate.signers == signatures
    }

    private val PackageInfo.code: Long
        get() = if (Build.VERSION.SDK_INT >= 28) longVersionCode else versionCode.toLong()

    private val PackageInfo.signers
        get() = if (Build.VERSION.SDK_INT >= 28) {
            signingInfo?.apkContentsSigners?.toSet().orEmpty()
        } else {
            signatures?.toSet().orEmpty()
        }

    companion object {
        private const val MAX_SIZE = 300L * 1024 * 1024
        private val partialName = Regex("[0-9a-f-]{36}\\.part")
        private val versionTag = Regex("[vV]?[0-9][0-9a-zA-Z.+_-]{1,73}")
        private val archiveName = Regex("update-${versionTag.pattern}\\.apk")
        private val stores = setOf(
            "com.android.vending", "com.huawei.appmarket", "com.xiaomi.market", "com.oppo.market",
            "com.heytap.market", "com.bbk.appstore", "com.tencent.android.qqdownloader", "com.hihonor.appmarket",
        )

        internal fun hash(file: File): String {
            val digest = MessageDigest.getInstance("SHA-256")
            file.inputStream().use { stream ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            return digest.digest().toHexString()
        }
    }
}
