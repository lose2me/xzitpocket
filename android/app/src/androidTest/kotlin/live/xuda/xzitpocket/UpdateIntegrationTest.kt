package live.xuda.xzitpocket

import android.content.Intent
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class UpdateIntegrationTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val updates = AppUpdates(context)
    private val directory = File(context.cacheDir, "updates").also { it.mkdirs() }

    @Test
    fun rejectsUntrustedPathsAndPrunesOnlyApplicationUpdateFiles() {
        val keep = File(directory, "unrelated.apk").apply { writeText("keep") }
        val old = File(directory, "update-v2.1.2.apk").apply { writeText("partial") }
        val part = File(directory, "${UUID.randomUUID()}.part").apply { writeText("incomplete") }
        try {
            assertThrows(IllegalArgumentException::class.java) {
                updates.verify(mapOf("tag" to "../../x"))
            }
            assertThrows(IllegalArgumentException::class.java) {
                updates.verify(mapOf("tag" to "v3.0.1", "partial" to "../other.apk"))
            }
            assertNull(updates.verify(mapOf("clean" to true)))
            assertTrue(keep.exists())
            assertFalse(old.exists())
            assertFalse(part.exists())
        } finally {
            keep.delete()
            old.delete()
            part.delete()
        }
    }

    @Test
    fun rejectsModifiedAndSameVersionArchivesWithoutStartingTheInstaller() {
        val tag = "v${updates.info()["version"]}"
        val file = File(directory, "update-$tag.apk")
        val base = mapOf("version" to tag.removePrefix("v"), "tag" to tag)
        try {
            file.writeText("not an apk")
            val damaged = base + mapOf("sha256" to "0".repeat(64), "size" to file.length())
            assertEquals("invalid" to null, updates.installer(damaged))
            assertFalse(file.exists())
            File(context.packageCodePath).copyTo(file)
            val current = base + mapOf("sha256" to AppUpdates.hash(file), "size" to file.length())
            assertEquals("invalid" to null, updates.installer(current))
            assertFalse(file.exists())
        } finally {
            file.delete()
        }
    }

    @Test
    fun installerOnlyGrantsReadAccessToTheSpecificVerifiedFile() {
        val file = File(directory, "update-v3.0.1.apk").apply { writeText("intent test") }
        try {
            val intent = updates.installIntent(file)
            val uri = intent.data!!
            assertEquals(Intent.ACTION_VIEW, intent.action)
            assertEquals("content", uri.scheme)
            assertEquals("${context.packageName}.share", uri.authority)
            assertEquals("application/vnd.android.package-archive", intent.type)
            assertEquals(Intent.FLAG_GRANT_READ_URI_PERMISSION, intent.flags)
            assertEquals("intent test", context.contentResolver.openInputStream(uri)!!.bufferedReader().use { it.readText() })
        } finally {
            file.delete()
        }
    }
}
