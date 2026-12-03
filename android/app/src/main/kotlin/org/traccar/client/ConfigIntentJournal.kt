package org.traccar.client

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONObject

/**
 * Isolated pending-intent storage for future local configuration recovery.
 * Not connected to preferences, tracking, network, or any Flutter channel.
 * Staging a record is NOT authorization to apply it or emit an applied ACK.
 */
internal class ConfigIntentJournal(
    context: Context,
    databaseName: String = DATABASE_NAME,
) : SQLiteOpenHelper(context.applicationContext, databaseName, null, 1) {

    data class Intent(
        val scopeEpoch: Long,
        val baseRevision: Long,
        val revision: Long,
        val baseline: Map<String, Any>,
        val patch: Map<String, Any>,
    )

    override fun onConfigure(db: SQLiteDatabase) {
        super.onConfigure(db)
        db.execSQL("PRAGMA synchronous=FULL")
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(SCHEMA)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        error("Configuration intent migration requires explicit review")
    }

    /** Fail if an earlier pending intent still needs a local recovery decision. */
    fun stage(intent: Intent) {
        val checked = checked(intent)
        val values = ContentValues().apply {
            put("singleton", 1)
            put("scope_epoch", checked.scopeEpoch)
            put("base_revision", checked.baseRevision)
            put("revision", checked.revision)
            put("baseline_json", JSONObject(checked.baseline).toString())
            put("patch_json", JSONObject(checked.patch).toString())
        }
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.insertOrThrow("pending_intent", null, values)
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun pending(): Intent? = read(writableDatabase)

    /**
     * Explicitly discard a matching pending record only. The eventual
     * coordinator must decide when recovery/discard is permitted. No SDK
     * mutation, automatic rollback, or ACK is performed by this method.
     */
    fun discardMatching(expected: Intent): Boolean {
        val checked = checked(expected)
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (read(db) != checked) return false
            check(db.delete("pending_intent", "singleton=1", null) == 1)
            db.setTransactionSuccessful()
            return true
        } finally {
            db.endTransaction()
        }
    }

    companion object {
        private const val DATABASE_NAME = "zalgps-config-intent.db"

        /** Local diagnostic only. Never create a DB, write settings or ACK. */
        fun inspect(context: Context, databaseName: String = DATABASE_NAME): String {
            return try {
                val file = context.getDatabasePath(databaseName)
                if (!file.exists()) return "absent"
                SQLiteDatabase.openDatabase(
                    file.absolutePath, null, SQLiteDatabase.OPEN_READONLY,
                ).use { db ->
                    if (db.version != 1) "unknown"
                    else if (read(db) == null) "empty" else "pending"
                }
            } catch (_: Exception) {
                "unknown"
            }
        }

        /** A read-only gate for app-layer watchdog recovery, not a native writer lock. */
        fun permitsWatchdogRecovery(context: Context, databaseName: String = DATABASE_NAME): Boolean =
            when (inspect(context, databaseName)) {
                "absent", "empty" -> true
                else -> false
            }

        private fun read(db: SQLiteDatabase): Intent? =
            db.rawQuery(
                "SELECT scope_epoch,base_revision,revision,baseline_json,patch_json FROM pending_intent WHERE singleton=1",
                null,
            ).use { cursor ->
                if (!cursor.moveToFirst()) return@use null
                checked(Intent(
                    cursor.getLong(0), cursor.getLong(1), cursor.getLong(2),
                    decode(cursor.getString(3)), decode(cursor.getString(4)),
                ))
            }

        private const val MAX_REVISION = 9007199254740991L
        private val bounds = mapOf(
            "interval" to 15L..3600L,
            "distance" to 10L..1000L,
            "heartbeat" to 60L..3600L,
            "sync_batch_size" to 1L..100L,
            "sync_batch_interval" to 30L..3600L,
            "heartbeat_max_age" to 30L..900L,
        )
        private val keys = bounds.keys + setOf("accuracy", "sync_mode", "adaptive_tracking")

        // Keep this DDL independently testable by the local SQLite reference.
        internal const val SCHEMA = """
            CREATE TABLE pending_intent (
                singleton INTEGER PRIMARY KEY CHECK(singleton=1),
                scope_epoch INTEGER NOT NULL CHECK(scope_epoch BETWEEN 0 AND 9007199254740991),
                base_revision INTEGER NOT NULL CHECK(base_revision BETWEEN 0 AND 9007199254740991),
                revision INTEGER NOT NULL CHECK(revision > base_revision AND revision <= 9007199254740991),
                baseline_json TEXT NOT NULL CHECK(length(baseline_json) BETWEEN 2 AND 4096),
                patch_json TEXT NOT NULL CHECK(length(patch_json) BETWEEN 2 AND 4096)
            )
        """

        private fun decode(raw: String): Map<String, Any> {
            require(raw.length <= 4096)
            val json = JSONObject(raw)
            return json.keys().asSequence().associateWith { json.get(it) }
        }

        private fun normalize(values: Map<String, Any>, remote: Boolean): Map<String, Any> {
            val snapshot = values.toMap()
            require(snapshot.isNotEmpty() && keys.containsAll(snapshot.keys))
            if (!remote) require(snapshot.keys == keys)
            return snapshot.mapValues { (key, value) ->
                when (key) {
                    "accuracy" -> {
                        val choices = if (remote) setOf("high", "medium", "low")
                            else setOf("highest", "high", "medium", "low")
                        require(value is String && value in choices)
                        value
                    }
                    "sync_mode" -> {
                        require(value is String && value in setOf("instant", "batch", "offline"))
                        value
                    }
                    "adaptive_tracking" -> {
                        require(value is Boolean)
                        value
                    }
                    else -> {
                        val number = when (value) {
                            is Int -> value.toLong()
                            is Long -> value
                            else -> error("Configuration integer required")
                        }
                        val range = if (remote) bounds.getValue(key) else 0L..2147483647L
                        require(number in range)
                        number
                    }
                }
            }
        }

        private fun checked(intent: Intent): Intent {
            require(intent.scopeEpoch in 0..MAX_REVISION)
            require(intent.baseRevision in 0..MAX_REVISION)
            require(intent.revision > intent.baseRevision && intent.revision <= MAX_REVISION)
            return intent.copy(
                baseline = normalize(intent.baseline, remote = false),
                patch = normalize(intent.patch, remote = true),
            )
        }
    }
}
