import 'dart:io';

import 'package:flutter/services.dart';

import 'enhanced_tracking_service.dart';
import 'geolocation_service.dart';
import 'preferences.dart';

/// Null means unavailable, not false or healthy. No location or device ID.
class DeviceDiagnostics {
  const DeviceDiagnostics({
    this.tracking,
    this.secureServer,
    this.enhanced,
    this.locationPermission,
    this.backgroundPermission,
    this.locationEnabled,
    this.validatedNetwork,
    this.batteryPercent,
    this.powerSaving,
  });

  final bool? tracking;
  final bool? secureServer;
  final EnhancedTrackingStatus? enhanced;
  final bool? locationPermission;
  final bool? backgroundPermission;
  final bool? locationEnabled;
  final bool? validatedNetwork;
  final int? batteryPercent;
  final bool? powerSaving;

  static bool? serverUsesHttps(String? value) {
    final uri = Uri.tryParse(value ?? '');
    if (uri == null || uri.host.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme)) return null;
    return uri.scheme == 'https';
  }

  static DeviceDiagnostics fromNative(Map<String, Object?>? raw, {
    bool? tracking, bool? secureServer, EnhancedTrackingStatus? enhanced,
  }) {
    bool? flag(String key) {
      final value = raw?[key];
      return value is bool ? value : null;
    }
    final battery = raw?['batteryPercent'];
    return DeviceDiagnostics(
      tracking: tracking, secureServer: secureServer, enhanced: enhanced,
      locationPermission: flag('locationPermission'),
      backgroundPermission: flag('backgroundPermission'),
      locationEnabled: flag('locationEnabled'),
      validatedNetwork: flag('validatedNetwork'),
      batteryPercent: battery is int && battery >= 0 && battery <= 100
          ? battery : null,
      powerSaving: flag('powerSaving'),
    );
  }
}

/// Read-only cross-platform capability boundary. Existing tracking writes
/// remain in GeolocationService. Unsupported native telemetry stays unknown.
abstract interface class TrackingDiagnosticsPort {
  Future<DeviceDiagnostics> read();
}

class SdkTrackingDiagnostics implements TrackingDiagnosticsPort {
  static const _channel = MethodChannel('zalgps/device_info');

  @override
  Future<DeviceDiagnostics> read() async {
    bool? tracking;
    bool? secureServer;
    EnhancedTrackingStatus? enhanced;
    Map<String, Object?>? native;
    try {
      tracking = await GeolocationService.tracker.isTracking()
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    try {
      secureServer = DeviceDiagnostics.serverUsesHttps(
        Preferences.instance.getString(Preferences.url),
      );
    } catch (_) {}
    if (Platform.isAndroid) {
      try {
        enhanced = await EnhancedTrackingService.getStatus()
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        native = await _channel.invokeMapMethod<String, Object?>('diagnostics')
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    return DeviceDiagnostics.fromNative(native, tracking: tracking,
        secureServer: secureServer, enhanced: enhanced);
  }
}
