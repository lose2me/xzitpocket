package live.xuda.xzitpocket

import android.content.Intent
import androidx.core.content.FileProvider
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.junit.Assert.*
import org.junit.Test

class ShareIntegrationTest {
    @Test
    fun diagnosticExportsOneTextFileWithoutInlineLogContents() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val bytes = "10 today\nend manual".toByteArray()
        val share = ShareProvider.diagnostic(context, bytes)
        val uri = share.clipData!!.getItemAt(0).uri!!
        try {
            assertEquals(Intent.ACTION_SEND, share.action)
            assertEquals(Intent.FLAG_GRANT_READ_URI_PERMISSION, share.flags)
            assertEquals("text/plain", share.type)
            assertFalse(share.hasExtra(Intent.EXTRA_TEXT))
            assertArrayEquals(bytes, context.contentResolver.openInputStream(uri)!!.use { it.readBytes() })
        } finally {
            context.contentResolver.delete(uri, null, null)
        }
    }

    @Test
    fun onlyTheImageReceivesTemporaryReadAccess() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val bytes = byteArrayOf(1, 2, 3, 4)
        val share = ShareProvider.card(context, "Code 123456", bytes)
        val uri = share.clipData!!.getItemAt(0).uri!!
        assertEquals(Intent.ACTION_SEND, share.action)
        assertEquals("image/png", share.type)
        assertEquals("Code 123456", share.getStringExtra(Intent.EXTRA_TEXT))
        assertEquals("content", uri.scheme)
        assertEquals("${context.packageName}.share", uri.authority)
        assertEquals("cards", uri.pathSegments.first())
        assertEquals(Intent.FLAG_GRANT_READ_URI_PERMISSION, share.flags)
        val resolver = context.contentResolver
        try {
            assertArrayEquals(bytes, resolver.openInputStream(uri)!!.use { it.readBytes() })
            assertThrows(IllegalArgumentException::class.java) {
                FileProvider.getUriForFile(context, uri.authority!!, File(context.filesDir, "nexio.db"))
            }
        } finally {
            resolver.delete(uri, null, null)
        }
    }
}
