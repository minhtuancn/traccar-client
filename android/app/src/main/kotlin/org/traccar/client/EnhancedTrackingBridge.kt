package org.traccar.client

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class EnhancedTrackingBridge(messenger: BinaryMessenger, context: Context) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val channel = MethodChannel(messenger, CHANNEL)

    init {
        channel.setMethodCallHandler { call, result ->
            scope.launch {
                try {
                    when (call.method) {
                        "configure" -> {
                            configure(call.arguments as? Map<*, *> ?: emptyMap<Any, Any>())
                            result.success(null)
                        }
                        "getStatus" -> result.success(getStatus())
                        "getConfiguredSettings" -> result.success(getConfiguredSettings())
                        "getJournalStatus" -> result.success(withContext(Dispatchers.IO) {
                            ConfigIntentJournal.inspect(appContext)
                        })
                        "syncNow" -> {
                            sharedTracker()?.syncNow()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Throwable) {
                    result.error(
                        error::class.simpleName ?: "enhancedTrackingError",
                        error.message,
                        null,
                    )
                }
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        scope.cancel()
    }

    private suspend fun configure(arguments: Map<*, *>) {
        val tracker = sharedTracker() ?: error("Tracker is not initialized")
        val current = tracker.config

        val adaptiveEnabled = arguments["adaptiveEnabled"] as? Boolean ?: true
        val heartbeatMaxAgeSeconds =
            ((arguments["heartbeatMaxAgeSeconds"] as? Number)?.toInt() ?: 300)
                .coerceAtLeast(0)
        val batchSize =
            ((arguments["batchSize"] as? Number)?.toInt() ?: 25)
                .coerceIn(1, 10_000)
        val batchIntervalSeconds =
            ((arguments["batchIntervalSeconds"] as? Number)?.toInt() ?: 60)
                .coerceAtLeast(1)
        val syncMode = when ((arguments["syncMode"] as? String)?.lowercase()) {
            "batch" -> SyncMode.BATCH
            "offline" -> SyncMode.OFFLINE
            else -> SyncMode.INSTANT
        }

        val enhanced = current.copy(
            location = current.location.copy(
                heartbeatMaxAgeSeconds = heartbeatMaxAgeSeconds,
            ),
            adaptiveTracking = current.adaptiveTracking.copy(
                enabled = adaptiveEnabled,
            ),
            smartSync = SmartSyncConfig(
                enabled = true,
                mode = syncMode,
                batchSize = batchSize,
                batchIntervalSeconds = batchIntervalSeconds,
            ),
        )

        if (enhanced != current) {
            tracker.updateConfig(enhanced)
        }
    }

    // Base configured values, not motion-adjusted/effective sampling cadence.
    // Do not expose identity, credentials, server URL or other settings.
    private suspend fun getConfiguredSettings(): Map<String, Any> {
        val config = sharedTracker()?.config ?: error("Tracker is not initialized")
        return mapOf(
            "accuracy" to config.location.accuracy.name.lowercase(),
            "distance" to config.location.distanceMeters,
            "interval" to config.location.intervalSeconds,
            "heartbeat" to config.location.heartbeatIntervalSeconds,
            "adaptive_tracking" to config.adaptiveTracking.enabled,
            "sync_mode" to config.smartSync.mode.name.lowercase(),
            "sync_batch_size" to config.smartSync.batchSize,
            "sync_batch_interval" to config.smartSync.batchIntervalSeconds,
            "heartbeat_max_age" to config.location.heartbeatMaxAgeSeconds,
        )
    }

    private suspend fun getStatus(): Map<String, Any?> {
        // Unknown tracker state must not look like an empty durable queue.
        val tracker = sharedTracker() ?: error("Tracker is not initialized")
        return mapOf(
            "profile" to tracker.profile.value.name.lowercase(),
            "syncMode" to tracker.config.smartSync.mode.name.lowercase(),
            "adaptiveEnabled" to tracker.config.adaptiveTracking.enabled,
            "pendingPositionCount" to tracker.pendingPositionCount(),
            "lastSuccessfulSyncMillis" to tracker.state.value.lastSuccessfulSyncMillis,
        )
    }

    companion object {
        private const val CHANNEL = "traccar_client/enhanced_tracking"
    }
}
