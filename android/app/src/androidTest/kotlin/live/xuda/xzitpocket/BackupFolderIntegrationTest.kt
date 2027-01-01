package live.xuda.xzitpocket

import android.os.Build
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import io.flutter.plugin.common.MethodCall
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

@SdkSuppress(minSdkVersion = Build.VERSION_CODES.Q)
class BackupFolderIntegrationTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "backup_20270101_040506_${UUID.randomUUID()}.json"

    // Open a fresh channel handler for every action to exercise persistence.
    private fun call(action: String, bytes: ByteArray? = null): Any {
        val args = mapOf("id" to "downloads", "action" to action, "name" to name, "bytes" to bytes)
        return BackupFolder(context).handle(MethodCall("backupFolder", args))
    }

    @Test
    fun manualBackupStaysInTheOriginalDownloadFolderAcrossHandlers() {
        val state = call("status") as Map<*, *>
        assertEquals("Download/Neixo_Schedule", state["downloads"])
        val content = """{"course":"大学物理"}""".toByteArray()
        assertFalse(name in call("list") as List<*>)
        assertEquals(true, call("write", content))
        try {
            assertTrue(name in call("list") as List<*>)
            assertArrayEquals(content, call("read") as ByteArray)
        } finally {
            assertEquals(true, call("remove"))
        }
        assertFalse(name in call("list") as List<*>)
    }

    @Test
    fun duplicateNameCannotOverwriteOrHideTheEarlierBackup() {
        val original = """{"semester":"spring"}""".toByteArray()
        assertEquals(true, call("write", original))
        try {
            assertThrows(IllegalStateException::class.java) {
                call("write", """{"semester":"autumn"}""".toByteArray())
            }
            assertArrayEquals(original, call("read") as ByteArray)
            assertEquals(1, (call("list") as List<*>).count { it == name })
        } finally {
            assertEquals(true, call("remove"))
        }
    }
}
