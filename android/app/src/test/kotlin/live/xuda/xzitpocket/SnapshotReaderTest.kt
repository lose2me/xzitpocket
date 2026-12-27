package live.xuda.xzitpocket

import java.util.concurrent.CompletionException
import java.util.concurrent.Executor
import org.junit.Assert.*
import org.junit.Test

class SnapshotReaderTest {
    private val queue = ArrayDeque<Runnable>()
    private val worker = Executor { queue.addLast(it) }

    @Test
    fun firstRequestSharesTheInFlightReadAndRetryIsFresh() {
        var attempts = 0
        val reader = SnapshotReader(worker) {
            if (attempts++ == 0) error("unavailable")
            "current"
        }
        assertEquals(1, queue.size)
        val first = reader.load(false)
        assertFalse(first.isDone)
        queue.removeFirst().run()
        assertThrows(CompletionException::class.java) { first.getNow(null) }
        val next = reader.load(false)
        queue.removeFirst().run()
        assertEquals("current", next.getNow(null))
        assertTrue(queue.isEmpty())
    }

    @Test
    fun recoveryAndSavingBeforeTheFirstLoadDiscardTheStartupSnapshot() {
        var latest = "startup"
        val reader = SnapshotReader(worker) { if (it) "previous" else latest }
        queue.removeFirst().run()
        val history = reader.load(true)
        latest = "recovered"
        val current = reader.load(false)
        queue.removeFirst().run()
        queue.removeFirst().run()
        assertEquals("previous", history.getNow(null))
        assertEquals("recovered", current.getNow(null))

        val reopened = SnapshotReader(worker) { latest }
        reopened.invalidate()
        worker.execute { latest = "saved" }
        val afterWrite = reopened.load(false)
        while (queue.isNotEmpty()) queue.removeFirst().run()
        assertEquals("saved", afterWrite.getNow(null))
    }
}
