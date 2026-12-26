package live.xuda.xzitpocket

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test

class IncomingScheduleTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val inbox = IncomingSchedule(context.packageName)
    private val uri = Uri.parse("content://example.invalid/documents/42")
    private fun view(item: Uri = uri) =
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(item, "text/calendar")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

    @Test
    fun consumesExtensionlessViewAndBothSendConventionsOnce() {
        val send = Intent(Intent.ACTION_SEND)
            .setType("application/json")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        for (intent in listOf(
            view(),
            Intent(send).putExtra(Intent.EXTRA_STREAM, uri),
            Intent(send).apply { clipData = ClipData.newRawUri("Schedule", uri) },
        )) {
            assertTrue(inbox.offer(intent))
            assertEquals(uri, inbox.take())
            assertNull(inbox.take())
        }
    }

    @Test
    fun ignoresHistoryUnsupportedTypesAndPrivateLocations() {
        for (intent in listOf(
            view().setFlags(0),
            view().addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY),
            view().setDataAndType(uri, "image/png"),
            view().setAction(Intent.ACTION_EDIT),
            view(Uri.fromFile(context.filesDir)),
            view(Uri.parse("https://example.invalid/a.ics")),
            view(Uri.parse("content://${context.packageName}.share/file")),
            view(Uri.parse("content://0@${context.packageName}.courses/active")),
        )) {
            assertFalse(inbox.offer(intent))
            assertNull(inbox.take())
        }
    }

    @Test
    fun flagsAloneNeverGiveAnExternalAppReadAccess() {
        assertTrue(inbox.offer(view()))
        assertThrows(IllegalArgumentException::class.java) {
            context.readIncomingSchedule(requireNotNull(inbox.take()))
        }
        assertNull(inbox.take())
    }
}
