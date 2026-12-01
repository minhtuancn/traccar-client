package org.traccar.client

import android.content.Context
import android.content.RestrictionsManager
import android.os.Bundle
import android.os.UserManager
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ManagedFieldRestrictionsTest {
    private fun rejects(bundle: Bundle) {
        try {
            ManagedFieldRestrictions.parse(bundle)
            fail("Invalid or pending policy accepted")
        } catch (_: IllegalStateException) {
            // expected
        }
    }

    @Test
    fun emptyAndUnrelatedRestrictionsHaveNoLocks() {
        assertTrue(ManagedFieldRestrictions.parse(Bundle()).isEmpty())
        val bundle = Bundle().apply { putString("unrelated", "synthetic") }
        assertTrue(ManagedFieldRestrictions.parse(bundle).isEmpty())
    }

    @Test
    fun validBooleanLocksArePreserved() {
        val bundle = Bundle().apply {
            putBoolean(UserManager.KEY_RESTRICTIONS_PENDING, false)
            putBoolean("zalgps_lock_url", true)
            putBoolean("zalgps_lock_interval", false)
        }
        assertEquals(mapOf("url" to true, "interval" to false),
            ManagedFieldRestrictions.parse(bundle))
    }

    @Test
    fun pendingOrMalformedPolicyFailsClosed() {
        rejects(Bundle().apply { putBoolean(UserManager.KEY_RESTRICTIONS_PENDING, true) })
        rejects(Bundle().apply { putString(UserManager.KEY_RESTRICTIONS_PENDING, "false") })
        rejects(Bundle().apply { putString("zalgps_lock_url", "true") })
        rejects(Bundle().apply { putBoolean("zalgps_lock_tracking", true) })
    }

    @Test
    fun realUnmanagedEmulatorObservationIsReadable() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val manager = context.getSystemService(Context.RESTRICTIONS_SERVICE) as RestrictionsManager
        val bundle = requireNotNull(manager.applicationRestrictions)
        assertTrue(ManagedFieldRestrictions.parse(bundle).values.none { it })
    }
}
