import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart';

import 'tracking_defaults.dart';

class Preferences {
  static Future<void>? _initFuture;
  static late SharedPreferencesWithCache instance;

  static const String appearance = 'zalgps_appearance';
  static const String guideRead = 'zalgps_guide_read_v1';
  static const String id = 'id';
  static const String url = 'url';
  static const String accuracy = 'accuracy';
  static const String distance = 'distance';
  static const String interval = 'interval';
  static const String angle = 'angle';
  static const String heartbeat = 'heartbeat';
  static const String buffer = 'buffer';
  static const String wakelock = 'wakelock';
  static const String stopDetection = 'stop_detection';
  static const String preferPlatformProviders = 'prefer_platform_providers';
  static const String password = 'password';
  static const String credentialRecordExpected = 'zalgps_credential_record_expected_v1';
  static const String credentialVerifierExpected = 'zalgps_credential_verifier_expected_v2';
  static const String passwordRetryExpected = 'zalgps_password_retry_expected_v1';
  static const String provisioningEligible = 'provisioning_eligible';
  static const String provisionedName = 'provisioned_name';
  static const String locationCommandsAllowed = 'location_commands_allowed';

  // Fork-only reliability settings. These are intentionally stored outside
  // the published traccar_client_sdk 1.0.11 Dart Config and applied through
  // the Android native bridge after every base init/setConfig call.
  static const String adaptiveTracking = 'adaptive_tracking';
  static const String syncMode = 'sync_mode';
  static const String syncBatchSize = 'sync_batch_size';
  static const String syncBatchInterval = 'sync_batch_interval';
  static const String heartbeatMaxAge = 'heartbeat_max_age';

  static Future<void> init() async {
    _initFuture ??= _createInstance();
    await _initFuture;
  }

  static Future<void> _createInstance() async {
    instance = await SharedPreferencesWithCache.create(
      sharedPreferencesOptions: Platform.isAndroid
          ? SharedPreferencesAsyncAndroidOptions(
              backend: SharedPreferencesAndroidBackendLibrary.SharedPreferences,
            )
          : SharedPreferencesOptions(),
      cacheOptions: SharedPreferencesWithCacheOptions(
        allowList: {
          appearance,
          guideRead,
          id,
          url,
          accuracy,
          distance,
          interval,
          angle,
          heartbeat,
          buffer,
          wakelock,
          stopDetection,
          preferPlatformProviders,
          password,
          credentialRecordExpected,
          credentialVerifierExpected,
          passwordRetryExpected,
          provisioningEligible,
          provisionedName,
          locationCommandsAllowed,
          adaptiveTracking,
          syncMode,
          syncBatchSize,
          syncBatchInterval,
          heartbeatMaxAge,
        },
      ),
    );
    if (Platform.isAndroid) {
      for (final key in {
        interval,
        distance,
        angle,
        heartbeat,
        syncBatchSize,
        syncBatchInterval,
        heartbeatMaxAge,
      }) {
        if (instance.get(key) is String) {
          await instance.setInt(
            key,
            int.tryParse(instance.getString(key) ?? '') ?? 0,
          );
        }
      }
    }
    if (instance.getString(id) == null) {
      await instance.setString(
        id,
        (Random.secure().nextInt(90000000) + 10000000).toString(),
      );
      await instance.setString(url, TrackingDefaults.serverUrl);
      await instance.setString(accuracy, TrackingDefaults.accuracy);
      await instance.setInt(interval, TrackingDefaults.interval);
      await instance.setInt(distance, TrackingDefaults.distance);
      await instance.setInt(heartbeat, TrackingDefaults.heartbeat);
      await instance.setBool(wakelock, TrackingDefaults.wakeLock);
      await instance.setBool(buffer, TrackingDefaults.buffer);
      await instance.setBool(stopDetection, TrackingDefaults.stopDetection);
      await instance.setBool(provisioningEligible, true);
      await instance.setBool(locationCommandsAllowed, false);
    }

    // Enhanced defaults are also applied to upgrades from the upstream app.
    if (instance.getBool(adaptiveTracking) == null) {
      await instance.setBool(adaptiveTracking, TrackingDefaults.adaptiveTracking);
    }
    if (instance.getString(syncMode) == null) {
      await instance.setString(syncMode, TrackingDefaults.syncMode);
    }
    if (instance.getInt(syncBatchSize) == null) {
      await instance.setInt(syncBatchSize, TrackingDefaults.syncBatchSize);
    }
    if (instance.getInt(syncBatchInterval) == null) {
      await instance.setInt(syncBatchInterval, TrackingDefaults.syncBatchInterval);
    }
    if (instance.getInt(heartbeatMaxAge) == null) {
      await instance.setInt(heartbeatMaxAge, TrackingDefaults.heartbeatMaxAge);
    }
  }

  static bool get canEnroll => instance.getBool(provisioningEligible) == true;

  static bool identityChanged({
    required String? currentId,
    required String? currentUrl,
    String? nextId,
    String? nextUrl,
  }) => (nextId != null && nextId != currentId) ||
      (nextUrl != null && nextUrl != currentUrl);

  static Future<void> disableEnrollment() async {
    if (canEnroll) await instance.setBool(provisioningEligible, false);
  }

  static Config buildConfig() {
    return Config(
      serverUrl: instance.getString(url) ?? '',
      deviceId: instance.getString(id) ?? '',
      location: LocationConfig(
        accuracy: switch (instance.getString(accuracy)) {
          'highest' => Accuracy.highest,
          'high' => Accuracy.high,
          'low' => Accuracy.low,
          _ => Accuracy.medium,
        },
        distanceMeters: instance.getInt(distance) ?? TrackingDefaults.legacyMissingDistance,
        intervalSeconds: instance.getInt(interval) ?? TrackingDefaults.legacyMissingInterval,
        angleDegrees: instance.getInt(angle) ?? TrackingDefaults.angle,
        heartbeatIntervalSeconds: instance.getInt(heartbeat) ?? TrackingDefaults.legacyMissingHeartbeat,
        stopDetection: instance.getBool(stopDetection) ?? TrackingDefaults.stopDetection,
      ),
      wakeLock: instance.getBool(wakelock) ?? TrackingDefaults.wakeLock,
      buffer: instance.getBool(buffer) ?? TrackingDefaults.buffer,
      preferPlatformProviders:
          instance.getBool(preferPlatformProviders) ?? TrackingDefaults.preferPlatformProviders,
    );
  }
}
