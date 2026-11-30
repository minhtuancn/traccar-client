package org.traccar.client

import android.os.Process
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.FileOutputStream

/**
 * Invoked only by the disposable-emulator host harness. Uses a unique
 * synthetic database; never opens the application's real journal.
 */
@RunWith(AndroidJUnit4::class)
class ConfigIntentProcessDeathTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val arguments = InstrumentationRegistry.getArguments()
    private val nonce = arguments.getString("journalNonce").orEmpty()
    private val phase = arguments.getString("journalPhase").orEmpty()

    private fun requirePhase(expected: String) {
        assumeTrue("Explicit host harness phase required", phase == expected)
        assertTrue("Invalid synthetic nonce", Regex("[a-f0-9]{32}").matches(nonce))
    }

    private val name get() = "test-process-death-$nonce.db"
    private val marker get() = File(context.filesDir, "test-process-death-$nonce.ready")
    private val intent = ConfigIntentJournal.Intent(
        7L, 1L, 2L,
        mapOf(
            "accuracy" to "highest", "distance" to 25L, "interval" to 30L,
            "heartbeat" to 0L, "adaptive_tracking" to true, "sync_mode" to "instant",
            "sync_batch_size" to 25L, "sync_batch_interval" to 60L,
            "heartbeat_max_age" to 300L,
        ),
        mapOf("interval" to 60L),
    )

    @Test
    fun stageAndHold() {
        requirePhase("stage")
        assertFalse(marker.exists())
        assertFalse(context.getDatabasePath(name).exists())
        val journal = ConfigIntentJournal(context, name)
        assertNull(journal.pending())
        journal.stage(intent)
        assertEquals(intent, journal.pending())
        holdUntilKilled()
        journal.close()
    }

    private fun holdUntilKilled() {
        // Publish readiness only after the intended stage has completed.
        // The host verifies this PID is alive before terminating it.
        val temporary = File(marker.parentFile, marker.name + ".tmp")
        FileOutputStream(temporary).use {
            it.write(Process.myPid().toString().toByteArray(Charsets.UTF_8))
            it.fd.sync()
        }
        assertTrue(temporary.renameTo(marker))
        Thread.sleep(120_000)
        fail("Host failed to terminate the staged process")
    }

    @Test
    fun holdUncommittedInsert() {
        requirePhase("insert")
        assertFalse(marker.exists())
        assertFalse(context.getDatabasePath(name).exists())
        val journal = ConfigIntentJournal(context, name)
        val db = journal.writableDatabase
        db.beginTransaction()
        try {
            // stage() has a nested transaction; the outer transaction is
            // deliberately never marked successful.
            journal.stage(intent)
            assertEquals(intent, journal.pending())
            assertTrue(db.inTransaction())
            holdUntilKilled()
        } finally {
            db.endTransaction()
            journal.close()
        }
    }

    @Test
    fun holdUncommittedDiscard() {
        requirePhase("discard")
        assertFalse(marker.exists())
        assertFalse(context.getDatabasePath(name).exists())
        val journal = ConfigIntentJournal(context, name)
        journal.stage(intent)
        val db = journal.writableDatabase
        db.beginTransaction()
        try {
            assertTrue(journal.discardMatching(intent))
            assertNull(journal.pending())
            assertTrue(db.inTransaction())
            holdUntilKilled()
        } finally {
            db.endTransaction()
            journal.close()
        }
    }

    private fun requireNewProcess() {
        assertTrue("Missing stage readiness", marker.isFile)
        val oldPid = marker.readText().trim().toInt()
        assertNotEquals("Recovery ran in the original process", oldPid, Process.myPid())
        assertTrue(context.getDatabasePath(name).isFile)
    }

    @Test
    fun recoverUncommittedInsert() {
        requirePhase("recoverInsert")
        requireNewProcess()
        ConfigIntentJournal(context, name).use { journal ->
            assertNull("Uncommitted insert must be rolled back", journal.pending())
            journal.stage(intent)
            assertEquals(intent, journal.pending())
            assertTrue(journal.discardMatching(intent))
        }
        assertTrue(context.deleteDatabase(name))
        assertTrue(marker.delete())
    }

    @Test
    fun recoverUncommittedDiscard() {
        requirePhase("recoverDiscard")
        requireNewProcess()
        ConfigIntentJournal(context, name).use { journal ->
            assertEquals("Uncommitted discard must be rolled back", intent, journal.pending())
            assertFalse(journal.discardMatching(intent.copy(revision = 3L)))
            assertEquals(intent, journal.pending())
            assertTrue(journal.discardMatching(intent))
            assertNull(journal.pending())
        }
        assertTrue(context.deleteDatabase(name))
        assertTrue(marker.delete())
    }

    @Test
    fun recoverInNewProcess() {
        requirePhase("recover")
        requireNewProcess()
        ConfigIntentJournal(context, name).use { journal ->
            assertEquals(intent, journal.pending())
            assertFalse(journal.discardMatching(intent.copy(revision = 3L)))
            assertEquals(intent, journal.pending())
            // Explicitly remove only this synthetic record.
            assertTrue(journal.discardMatching(intent))
            assertNull(journal.pending())
        }
        assertTrue(context.deleteDatabase(name))
        assertTrue(marker.delete())
    }
}
