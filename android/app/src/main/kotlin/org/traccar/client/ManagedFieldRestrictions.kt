package org.traccar.client

import android.os.Bundle
import android.os.UserManager

/** Decode OS restrictions without writing policy, tracking or application data. */
internal object ManagedFieldRestrictions {
    private val fields = setOf(
        "id", "url", "accuracy", "interval", "distance", "angle",
        "heartbeat", "buffer", "wakelock", "stop_detection", "prefer_platform_providers",
        "adaptive_tracking", "sync_mode", "sync_batch_size", "sync_batch_interval",
        "heartbeat_max_age",
    )

    @Suppress("DEPRECATION")
    fun parse(restrictions: Bundle): Map<String, Boolean> {
        // Android's public pending flag belongs to UserManager (API 22+).
        // Pending or malformed policy is not evidence of an unlocked device.
        if (restrictions.containsKey(UserManager.KEY_RESTRICTIONS_PENDING)) {
            val pending = restrictions.get(UserManager.KEY_RESTRICTIONS_PENDING)
            check(pending == false) { "Restrictions pending or invalid" }
        }
        val locks = mutableMapOf<String, Boolean>()
        for (key in restrictions.keySet()) {
            if (!key.startsWith("zalgps_lock_")) continue
            val field = key.removePrefix("zalgps_lock_")
            check(field in fields) { "Unknown lock field" }
            val value = restrictions.get(key)
            check(value is Boolean) { "Invalid lock value" }
            locks[field] = value
        }
        return locks.toMap()
    }
}
