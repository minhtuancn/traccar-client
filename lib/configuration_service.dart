import 'dart:io';

import 'admin_authorization.dart';
import 'config_journal_status.dart';
import 'client_policy_service.dart';
import 'password_service.dart';
import 'configuration_import.dart';
import 'configuration_write_gate.dart';
import 'remote_config_policy.dart';
import 'enhanced_tracking_service.dart';
import 'geolocation_service.dart';
import 'preferences.dart';
import 'tracking_presets.dart';

class ConfigurationService {
  static final _writes = ConfigurationWriteGate.shared;

  /// Existing user-authorized settings edit. Keep local value semantics
  /// (including highest accuracy and disabled heartbeat) unchanged.
  static Future<void> applyLocalSetting(String key, Object value, {required AdminGrant grant}) {
    return _writes.run(() async {
      PasswordService.require(grant, AdminScope.settings);
      await ClientPolicyService.requireFields([key]);
      await ConfigRecoveryGuard.requireClear();
      PasswordService.require(grant, AdminScope.settings);
      const strings = {
        Preferences.id, Preferences.url, Preferences.accuracy, Preferences.syncMode,
      };
      const integers = {
        Preferences.distance, Preferences.interval, Preferences.angle,
        Preferences.heartbeat, Preferences.syncBatchSize,
        Preferences.syncBatchInterval, Preferences.heartbeatMaxAge,
      };
      const booleans = {
        Preferences.buffer, Preferences.wakelock, Preferences.stopDetection,
        Preferences.preferPlatformProviders, Preferences.adaptiveTracking,
      };
      if (strings.contains(key) && value is String) {
        // Compare identity inside the queue, not against a stale dialog value.
        if ((key == Preferences.id || key == Preferences.url) &&
            Preferences.instance.getString(key) != value) {
          await Preferences.disableEnrollment();
          await Preferences.instance.remove(Preferences.provisionedName);
        }
        await Preferences.instance.setString(key, value);
      } else if (integers.contains(key) && value is int) {
        await Preferences.instance.setInt(key, value);
      } else if (booleans.contains(key) && value is bool) {
        await Preferences.instance.setBool(key, value);
      } else {
        throw ArgumentError('Unsupported local setting');
      }
      if (key == Preferences.syncMode || key == Preferences.adaptiveTracking) {
        await EnhancedTrackingService.apply();
      } else {
        await GeolocationService.setConfig(Preferences.buildConfig());
      }
    });
  }

  /// Finalize the existing enrollment only after acquiring write ownership.
  /// The network request is deliberately outside the queue.
  static Future<void> finalizeEnrollment({
    required AdminGrant grant,
    required int expectedStopEpoch,
    required String? expectedId,
    required String? expectedUrl,
    required String registeredId,
    required String registeredName,
    required String registeredUrl,
    required bool linkExisting,
  }) {
    return _writes.run(() async {
      PasswordService.require(grant, AdminScope.enrollment);
      await ClientPolicyService.requireFields([Preferences.id, Preferences.url]);
      await ConfigRecoveryGuard.requireClear();
      if (expectedStopEpoch != _writes.stopEpoch ||
          (!linkExisting && !Preferences.canEnroll) ||
          Preferences.instance.getString(Preferences.id) != expectedId ||
          Preferences.instance.getString(Preferences.url) != expectedUrl ||
          (linkExisting && registeredId != expectedId) ||
          await GeolocationService.tracker.isTracking()) {
        throw StateError('Tracking configuration changed during enrollment');
      }
      PasswordService.require(grant, AdminScope.enrollment, consume: true);
      if (!linkExisting) {
        await _applyParameters(
          {Preferences.id: registeredId},
          url: registeredUrl,
          provisioning: true,
        );
      }
      await Preferences.instance.setString(
          Preferences.provisionedName, registeredName);
      await Preferences.disableEnrollment();
    });
  }

  static ConfigurationImportReview reviewUri(Uri uri) {
    final id = Preferences.instance.getString(Preferences.id);
    final url = Preferences.instance.getString(Preferences.url);
    final settings = ConfigurationImport.parse(uri, currentUrl: url, currentId: id);
    return _reviewTuning(settings, id: id, url: url);
  }

  static ConfigurationImportReview reviewPreset(TrackingPreset preset) {
    if (!Platform.isAndroid) throw UnsupportedError('Android preset integration only');
    return _reviewTuning(TrackingPresets.values(preset),
      id: Preferences.instance.getString(Preferences.id),
      url: Preferences.instance.getString(Preferences.url));
  }

  static ConfigurationImportReview _reviewTuning(Map<String, Object> settings,
      {required String? id, required String? url}) {
    return ConfigurationImportReview(id: id, url: url, settings: settings,
      baseline: {for (final key in settings.keys) key: Preferences.instance.get(key)});
  }

  static Future<void> applyReviewedImport(ConfigurationImportReview review, {required AdminGrant grant}) {
    return _writes.run(() async {
      final validated = RemoteConfigPolicy.validate({
        'schema': 1, 'revision': 1, 'settings': review.settings,
      }, 0).settings;
      await ClientPolicyService.requireFields(validated.keys);
      await ConfigRecoveryGuard.requireClear();
      if (!review.matches(
        currentId: Preferences.instance.getString(Preferences.id),
        currentUrl: Preferences.instance.getString(Preferences.url),
        current: {for (final key in validated.keys) key: Preferences.instance.get(key)},
      ) || await GeolocationService.tracker.isTracking()) {
        throw StateError('Configuration review stale or tracking active');
      }
      if (validated.containsKey(Preferences.syncMode) &&
          !TrackingPresets.supportsBuffer(validated,
            bufferEnabled: Preferences.instance.getBool(Preferences.buffer) ?? true)) {
        throw StateError('Batch and offline sync require buffering');
      }
      PasswordService.require(grant, AdminScope.import, consume: true);
      await _applyParameters(validated, url: null, provisioning: false);
    });
  }

  static Future<void> _applyParameters(
    Map<String, dynamic> parameters, {
    required String? url,
    required bool provisioning,
  }) async {
    if (!provisioning && Preferences.identityChanged(
      currentId: Preferences.instance.getString(Preferences.id),
      currentUrl: Preferences.instance.getString(Preferences.url),
      nextId: parameters[Preferences.id]?.toString(),
      nextUrl: url,
    )) {
      await Preferences.disableEnrollment();
      await Preferences.instance.remove(Preferences.provisionedName);
    }
    if (url != null) {
      await Preferences.instance.setString(Preferences.url, url);
    }
    await _applyStringParameter(parameters, Preferences.id);
    await _applyStringParameter(parameters, Preferences.accuracy);
    await _applyIntParameter(parameters, Preferences.distance);
    await _applyIntParameter(parameters, Preferences.interval);
    await _applyIntParameter(parameters, Preferences.angle);
    await _applyIntParameter(parameters, Preferences.heartbeat);
    await _applyBoolParameter(parameters, Preferences.buffer);
    await _applyBoolParameter(parameters, Preferences.wakelock);
    await _applyBoolParameter(parameters, Preferences.stopDetection);
    await _applyBoolParameter(parameters, Preferences.preferPlatformProviders);

    await _applyBoolParameter(parameters, Preferences.adaptiveTracking);
    await _applySyncMode(parameters);
    await _applyIntParameter(parameters, Preferences.syncBatchSize);
    await _applyIntParameter(parameters, Preferences.syncBatchInterval);
    await _applyIntParameter(parameters, Preferences.heartbeatMaxAge);

    await GeolocationService.setConfig(Preferences.buildConfig());
  }

  static Future<void> _applyStringParameter(
    Map<String, dynamic> parameters,
    String key,
  ) async {
    final value = parameters[key];
    if (value != null) {
      await Preferences.instance.setString(key, value.toString());
    }
  }

  static Future<void> _applySyncMode(Map<String, dynamic> parameters) async {
    final value = parameters[Preferences.syncMode]?.toString().toLowerCase();
    if (value == 'instant' || value == 'batch' || value == 'offline') {
      await Preferences.instance.setString(Preferences.syncMode, value!);
    }
  }

  static Future<void> _applyIntParameter(
    Map<String, dynamic> parameters,
    String key,
  ) async {
    final raw = parameters[key];
    final value = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
    if (value != null) {
      await Preferences.instance.setInt(key, value);
    }
  }

  static Future<void> _applyBoolParameter(
    Map<String, dynamic> parameters,
    String key,
  ) async {
    final raw = parameters[key];
    if (raw is bool) {
      await Preferences.instance.setBool(key, raw);
    } else if (raw is String) {
      switch (raw.toLowerCase()) {
        case 'false':
          await Preferences.instance.setBool(key, false);
        case 'true':
          await Preferences.instance.setBool(key, true);
      }
    }
  }
}
