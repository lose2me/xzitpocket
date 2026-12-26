package live.xuda.xzitpocket

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.provider.Settings
import java.security.MessageDigest

/** Called only from the consented Dart session. Never return the raw Android ID. */
internal object AppProfile {
    @SuppressLint("HardwareIds")
    @Suppress("DEPRECATION")
    fun read(context: Context): Map<String, Any> {
        val pkg = context.packageManager.getPackageInfo(context.packageName, 0)
        val id = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID)
        val version = pkg.versionName.orEmpty()
        return mapOf(
            "device_id" to identifier(id),
            "device_model" to Build.MODEL,
            "brand" to Build.BRAND,
            "manufacturer" to Build.MANUFACTURER,
            "os_version" to Build.VERSION.RELEASE,
            "sdk_level" to Build.VERSION.SDK_INT,
            "platform" to "android",
            "app_version" to version,
            "build" to if (Build.VERSION.SDK_INT >= 28) pkg.longVersionCode else pkg.versionCode.toLong(),
        )
    }

    fun identifier(id: String?): String {
        if (id.isNullOrBlank() || id == "9774d56d682e549c") return ""
        val bytes = MessageDigest.getInstance("SHA-256").digest("nexio-device-v1:$id".encodeToByteArray())
        return bytes.toHexString()
    }
}
