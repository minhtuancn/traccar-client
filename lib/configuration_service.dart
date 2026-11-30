import 'configuration_write_gate.dart';
import 'enhanced_tracking_service.dart';
import 'geolocation_service.dart';
import 'preferences.dart';

class ConfigurationService {
  static final _writes = ConfigurationWriteGate.shared;

  /// Existing user-authorized settings edit. Keep local value semantics
  /// (including highest accuracy and disabled heartbeat) unchanged.
  static Future<void> applyLocalSetting(String key, Object value) {
    return _writes.run(() async {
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
    required String? expectedId,
    required String? expectedUrl,
    required String registeredId,
    required String registeredName,
    required String registeredUrl,
    required bool linkExisting,
  }) {
    return _writes.run(() async {
      if ((!linkExisting && !Preferences.canEnroll) ||
          Preferences.instance.getString(Preferences.id) != expectedId ||
          Preferences.instance.getString(Preferences.url) != expectedUrl ||
          (linkExisting && registeredId != expectedId) ||
          await GeolocationService.tracker.isTracking()) {
        throw StateError('Tracking configuration changed during enrollment');
      }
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

  static Future<void> applyUri(Uri uri) async {
    final url = (uri.scheme == 'http' || uri.scheme == 'https')
        ? '${uri.origin}${uri.path}'
        : uri.queryParameters['url'];
    await applyParameters(uri.queryParameters, url: url);
  }

  static Future<void> applyManagedConfig(Map<String, dynamic> config) async {
    await applyParameters(config, url: config[Preferences.url]?.toString());
  }

  static Future<void> applyParameters(
    Map<String, dynamic> parameters, {
    String? url,
    bool provisioning = false,
  }) {
    // Snapshot the incoming map before queued execution.
    final snapshot = Map<String, dynamic>.of(parameters);
    return _writes.run(() => _applyParameters(snapshot,
        url: url, provisioning: provisioning));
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
