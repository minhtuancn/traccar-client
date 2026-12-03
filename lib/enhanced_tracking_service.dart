import 'dart:io';

import 'package:flutter/services.dart';

import 'preferences.dart';
import 'tracking_defaults.dart';

class EnhancedTrackingStatus {
  const EnhancedTrackingStatus({
    required this.profile,
    required this.syncMode,
    required this.adaptiveEnabled,
    required this.pendingPositionCount,
    required this.lastSuccessfulSyncMillis,
  });

  final String profile;
  final String syncMode;
  final bool adaptiveEnabled;
  final int pendingPositionCount;
  final int? lastSuccessfulSyncMillis;

  /// Decode only measured native values. Missing or malformed values are
  /// unknown, not evidence that the queue is empty or tracking is healthy.
  factory EnhancedTrackingStatus.fromNative(Map<String, Object?>? raw) {
    if (raw == null) throw const FormatException('Status unavailable');
    final profile = raw['profile'];
    final mode = raw['syncMode'];
    final adaptive = raw['adaptiveEnabled'];
    final pending = raw['pendingPositionCount'];
    final last = raw['lastSuccessfulSyncMillis'];
    if (profile is! String || profile.isEmpty || profile.length > 64 ||
        mode is! String || !const {'instant', 'batch', 'offline'}.contains(mode) ||
        adaptive is! bool || pending is! int || pending < 0 ||
        !raw.containsKey('lastSuccessfulSyncMillis') ||
        (last != null && (last is! int || last < 0 || last > 8640000000000000))) {
      throw const FormatException('Invalid native status');
    }
    return EnhancedTrackingStatus(
      profile: profile,
      syncMode: mode,
      adaptiveEnabled: adaptive,
      pendingPositionCount: pending,
      lastSuccessfulSyncMillis: last is int && last > 0 ? last : null,
    );
  }
}

class EnhancedTrackingService {
  static const MethodChannel _channel =
      MethodChannel('traccar_client/enhanced_tracking');

  static Future<void> apply() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('configure', {
      'adaptiveEnabled':
          Preferences.instance.getBool(Preferences.adaptiveTracking) ?? TrackingDefaults.adaptiveTracking,
      'syncMode':
          Preferences.instance.getString(Preferences.syncMode) ?? TrackingDefaults.syncMode,
      'batchSize':
          Preferences.instance.getInt(Preferences.syncBatchSize) ?? TrackingDefaults.syncBatchSize,
      'batchIntervalSeconds':
          Preferences.instance.getInt(Preferences.syncBatchInterval) ?? TrackingDefaults.syncBatchInterval,
      'heartbeatMaxAgeSeconds':
          Preferences.instance.getInt(Preferences.heartbeatMaxAge) ?? TrackingDefaults.heartbeatMaxAge,
    });
  }

  static Future<EnhancedTrackingStatus?> getStatus() async {
    if (!Platform.isAndroid) return null;
    final raw = await _channel
        .invokeMapMethod<String, Object?>('getStatus');
    return EnhancedTrackingStatus.fromNative(raw);
  }

  static Future<void> syncNow() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('syncNow');
  }
}
