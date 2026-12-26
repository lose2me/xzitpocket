package live.xuda.xzitpocket.wearable

import com.xiaomi.xms.wearable.exception.AppNotInstalledException
import com.xiaomi.xms.wearable.exception.DeviceDisconnectedException
import com.xiaomi.xms.wearable.exception.PermissionDeniedException
import com.xiaomi.xms.wearable.exception.SignatureVerifyFailedException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class BandLinkTest {
    @Test
    fun launchesOnceAndOnlyCountsCompletedFrames() = runBlocking {
        val events = mutableListOf<String>()
        val frames = listOf("one", "two", "three").map { it.encodeToByteArray() }
        sendBandFrames(frames, { events += "launch" }, { events += it.decodeToString() }) { n, total ->
            events += "$n/$total"
        }
        assertEquals(listOf("0/3", "launch", "one", "1/3", "two", "2/3", "three", "3/3"), events)
    }

    @Test
    fun failedMiddleFrameIsNeverReportedAsAWholeTransfer() {
        val sent = mutableListOf<Int>()
        val attempted = mutableListOf<Int>()
        assertThrows(DeviceDisconnectedException::class.java) {
            runBlocking {
                sendBandFrames(List(3) { byteArrayOf(it.toByte()) }, {}, { frame ->
                    val index = frame.single().toInt()
                    attempted += index
                    if (index == 1) throw DeviceDisconnectedException("offline")
                }) { n, _ -> sent += n }
            }
        }
        assertEquals(listOf(0, 1), attempted)
        assertEquals(listOf(0, 1), sent)
    }

    @Test
    fun opensBeforeSubmittingAndStopsAfterSuccess() = runBlocking {
        val calls = mutableListOf<String>()
        submitToBand({ calls += "open" }, { calls += "send" })
        assertEquals(listOf("open", "send"), calls)
    }

    @Test
    fun openingFailurePreventsSubmission() {
        assertThrows(AppNotInstalledException::class.java) {
            runBlocking {
                submitToBand({ throw AppNotInstalledException("missing") }, { fail() })
            }
        }
    }

    @Test
    fun givesTheNewChannelOnlyOneRetry() {
        var attempts = 0
        assertThrows(IllegalStateException::class.java) {
            runBlocking {
                submitToBand({}) {
                    attempts++
                    error("channel closed")
                }
            }
        }
        assertEquals(2, attempts)
    }

    @Test
    fun closingThePageCancelsTheDelayedSend() = runBlocking {
        var attempts = 0
        val job = launch(start = CoroutineStart.UNDISPATCHED) {
            submitToBand({}) {
                attempts++
                error("initializing")
            }
        }
        job.cancelAndJoin()
        assertEquals(1, attempts)
    }

    @Test
    fun terminalErrorsAreNeverRetried() {
        for (failure in listOf(
            PermissionDeniedException("denied"),
            SecurityException(),
            SignatureVerifyFailedException("mismatch"),
            AppNotInstalledException("missing"),
            DeviceDisconnectedException("offline"),
            CancellationException(),
        )) {
            var attempts = 0
            val caught = assertThrows(failure.javaClass) {
                runBlocking {
                    submitToBand({}) {
                        attempts++
                        throw failure
                    }
                }
            }
            assertSame(failure, caught)
            assertEquals(1, attempts)
        }
    }
}
