package org.traccar.client

import android.Manifest
import android.app.admin.DevicePolicyManager
import android.content.RestrictionsManager
import android.content.Context
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import androidx.core.location.LocationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var enhancedTrackingBridge: EnhancedTrackingBridge? = null
    private var updateInstaller: UpdateInstaller? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        enhancedTrackingBridge?.dispose()
        enhancedTrackingBridge = EnhancedTrackingBridge(
            flutterEngine.dartExecutor.binaryMessenger,
            applicationContext,
        )

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "zalgps/device_info",
        ).setMethodCallHandler { call, result ->
            if (call.method == "model") {
                result.success("${Build.MANUFACTURER} ${Build.MODEL}".trim())
            } else if (call.method == "diagnostics") {
                result.success(readDiagnostics())
            } else if (call.method == "configurationPolicy") {
                try {
                    result.success(readConfigurationPolicy())
                } catch (_: Exception) {
                    result.error("policy_unavailable", "Configuration policy unavailable", null)
                }
            } else {
                result.notImplemented()
            }
        }

        updateInstaller?.dispose()
        val installer = UpdateInstaller(this)
        updateInstaller = installer
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "zalgps/update_installer",
        ).setMethodCallHandler(installer::handle)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "zalgps/update_info",
        ).setMethodCallHandler { call, result ->
            if (call.method == "versionCode") {
                @Suppress("DEPRECATION")
                val info = packageManager.getPackageInfo(packageName, 0)
                @Suppress("DEPRECATION")
                val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                result.success(code)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WATCHDOG_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "arm" -> {
                    TrackingWatchdogScheduler.schedule(applicationContext)
                    result.success(null)
                }
                "cancel" -> {
                    TrackingWatchdogScheduler.cancel(applicationContext)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun readConfigurationPolicy(): Map<String, Any> {
        val manager = getSystemService(Context.RESTRICTIONS_SERVICE) as? RestrictionsManager
            ?: error("Restrictions unavailable")
        val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
            ?: error("Device policy unavailable")
        val restrictions = manager.applicationRestrictions ?: error("Restrictions unavailable")
        val locks = ManagedFieldRestrictions.parse(restrictions)
        return mapOf(
            "deviceOwner" to dpm.isDeviceOwnerApp(packageName),
            "profileOwner" to dpm.isProfileOwnerApp(packageName),
            "locks" to locks,
        )
    }

    private fun readDiagnostics(): Map<String, Any?> {
        fun granted(permission: String): Boolean =
            checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        val foreground = granted(Manifest.permission.ACCESS_FINE_LOCATION) ||
            granted(Manifest.permission.ACCESS_COARSE_LOCATION)
        val background = foreground && (Build.VERSION.SDK_INT < 29 ||
            granted(Manifest.permission.ACCESS_BACKGROUND_LOCATION))
        val location = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        val connectivity = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val validated = try {
            connectivity?.let {
                it.getNetworkCapabilities(it.activeNetwork)
                    ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) ?: false
            }
        } catch (_: SecurityException) { null }
        val battery = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
        val percent = battery?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            ?.takeIf { it in 0..100 }
        val power = getSystemService(Context.POWER_SERVICE) as? PowerManager
        return mapOf(
            "locationPermission" to foreground,
            "backgroundPermission" to background,
            "locationEnabled" to location?.let { LocationManagerCompat.isLocationEnabled(it) },
            "validatedNetwork" to validated,
            "batteryPercent" to percent,
            "powerSaving" to power?.isPowerSaveMode,
        )
    }

    override fun onDestroy() {
        updateInstaller?.dispose()
        updateInstaller = null
        enhancedTrackingBridge?.dispose()
        enhancedTrackingBridge = null
        super.onDestroy()
    }

    companion object {
        private const val WATCHDOG_CHANNEL = "traccar_client/watchdog"
    }
}
