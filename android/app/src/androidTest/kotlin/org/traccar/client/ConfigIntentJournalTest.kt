package org.traccar.client

import android.content.Context
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class ConfigIntentJournalTest {
    private lateinit var context: Context
    private lateinit var name: String
    private lateinit var journal: ConfigIntentJournal

    private val baseline = mapOf<String, Any>(
        "accuracy" to "highest", "distance" to 25L, "interval" to 30L,
        "heartbeat" to 0L, "adaptive_tracking" to true, "sync_mode" to "instant",
        "sync_batch_size" to 25L, "sync_batch_interval" to 60L,
        "heartbeat_max_age" to 300L,
    )

    private fun intent(revision: Long = 2L) = ConfigIntentJournal.Intent(
        7L, 1L, revision, baseline, mapOf("interval" to 60L),
    )

    @Before
    fun setup() {
        context = InstrumentationRegistry.getInstrumentation().targetContext
        name = "test-config-intent-${UUID.randomUUID()}.db"
        journal = ConfigIntentJournal(context, name)
    }

    @After
    fun cleanup() {
        journal.close()
        context.deleteDatabase(name)
    }

    @Test
    fun inspectionDoesNotCreateDatabaseAndReportsPending() {
        assertEquals("absent", ConfigIntentJournal.inspect(context, name))
        assertTrue(ConfigIntentJournal.permitsWatchdogRecovery(context, name))
        assertFalse(context.getDatabasePath(name).exists())
        assertNull(journal.pending())
        assertEquals("empty", ConfigIntentJournal.inspect(context, name))
        assertTrue(ConfigIntentJournal.permitsWatchdogRecovery(context, name))
        journal.stage(intent())
        assertEquals("pending", ConfigIntentJournal.inspect(context, name))
        assertFalse(ConfigIntentJournal.permitsWatchdogRecovery(context, name))
        assertEquals(intent(), journal.pending())
    }

    @Test
    fun inspectionFailsClosedOnCorruptJournal() {
        journal.stage(intent())
        journal.writableDatabase.execSQL(
            "UPDATE pending_intent SET patch_json = ? WHERE singleton=1",
            arrayOf<Any>("{\"tracking\":true}"),
        )
        assertEquals("unknown", ConfigIntentJournal.inspect(context, name))
        assertFalse(ConfigIntentJournal.permitsWatchdogRecovery(context, name))
        journal.writableDatabase.rawQuery(
            "SELECT count(*) FROM pending_intent", null,
        ).use { cursor ->
            assertTrue(cursor.moveToFirst())
            assertEquals(1, cursor.getInt(0))
        }
    }

    @Test
    fun persistsAcrossHelperReopen() {
        assertNull(journal.pending())
        journal.stage(intent())
        journal.close()
        journal = ConfigIntentJournal(context, name)
        assertEquals(intent(), journal.pending())
    }

    @Test
    fun secondIntentCannotReplaceFirst() {
        journal.stage(intent())
        try {
            journal.stage(intent(3L))
            fail("second intent unexpectedly succeeded")
        } catch (_: android.database.sqlite.SQLiteConstraintException) {
            // The original transaction remains recoverable.
        }
        assertEquals(intent(), journal.pending())
    }

    @Test
    fun discardRequiresExactMatch() {
        journal.stage(intent())
        assertFalse(journal.discardMatching(intent(3L)))
        assertEquals(intent(), journal.pending())
        assertTrue(journal.discardMatching(intent()))
        assertNull(journal.pending())
    }

    @Test
    fun corruptedStoredPatchIsNotTreatedAsMissingOrDiscarded() {
        journal.stage(intent())
        journal.writableDatabase.execSQL(
            "UPDATE pending_intent SET patch_json = ? WHERE singleton=1",
            arrayOf<Any>("{\"tracking\":true}"),
        )
        try {
            journal.pending()
            fail("corrupted intent unexpectedly accepted")
        } catch (_: IllegalArgumentException) {
            // Unknown fields fail closed; do not clear the recovery record.
        }
        try {
            journal.discardMatching(intent())
            fail("corrupted intent unexpectedly discarded")
        } catch (_: IllegalArgumentException) {
            // An explicit future recovery path is required.
        }
        journal.writableDatabase.rawQuery(
            "SELECT count(*) FROM pending_intent", null,
        ).use { cursor ->
            assertTrue(cursor.moveToFirst())
            assertEquals(1, cursor.getInt(0))
        }
    }

    @Test
    fun invalidScopeAndRevisionDoNotPersist() {
        val invalid = listOf(
            intent().copy(scopeEpoch = -1L),
            intent().copy(scopeEpoch = 9007199254740992L),
            intent().copy(baseRevision = -1L),
            intent().copy(revision = 1L),
            intent().copy(revision = 9007199254740992L),
        )
        for (candidate in invalid) {
            try {
                journal.stage(candidate)
                fail("invalid scope or revision unexpectedly accepted")
            } catch (_: IllegalArgumentException) {
            }
            assertNull(journal.pending())
        }
    }

    @Test
    fun malformedOrForbiddenIntentsDoNotPersist() {
        for (patch in listOf(
            mapOf<String, Any>("tracking" to true),
            mapOf<String, Any>("interval" to 0L),
            mapOf<String, Any>("interval" to 30.0),
        )) {
            try {
                journal.stage(intent().copy(patch = patch))
                fail("invalid intent unexpectedly succeeded")
            } catch (_: IllegalArgumentException) {
            } catch (_: IllegalStateException) {
            }
            assertNull(journal.pending())
        }
    }
}
