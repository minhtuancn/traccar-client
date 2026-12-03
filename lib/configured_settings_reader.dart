import 'package:flutter/services.dart';

import 'remote_config_policy.dart';

/// Read-only SDK configuration snapshot. These are configured base values,
/// not the effective motion-adapted sampling rate or proof of GPS delivery.
class ConfiguredSettingsReader {
  static const _channel = MethodChannel('traccar_client/enhanced_tracking');
  static const _integerKeys = {
    'distance', 'interval', 'heartbeat', 'sync_batch_size',
    'sync_batch_interval', 'heartbeat_max_age',
  };
  static const _keys = {
    ..._integerKeys, 'accuracy', 'adaptive_tracking', 'sync_mode',
  };

  static Future<Map<String, Object>> read() async {
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'getConfiguredSettings',
    );
    return parse(raw);
  }

  static Map<String, Object> parse(Map<String, Object?>? raw) {
    const invalid = FormatException('SDK configuration unavailable or invalid');
    if (raw == null || raw.length != _keys.length ||
        !_keys.every(raw.containsKey)) {
      throw invalid;
    }
    // Local configuration is deliberately broader than the remote allowlist:
    // highest accuracy and zero heartbeat are legitimate existing values.
    for (final key in _integerKeys) {
      final value = raw[key];
      if (value is! int || value < 0 || value > 2147483647) throw invalid;
    }
    if (raw['adaptive_tracking'] is! bool ||
        !const {'highest', 'high', 'medium', 'low'}.contains(raw['accuracy']) ||
        !const {'instant', 'batch', 'offline'}.contains(raw['sync_mode'])) {
      throw invalid;
    }
    return Map.unmodifiable({
      for (final entry in raw.entries) entry.key: entry.value as Object,
    });
  }

  /// Validate the proposed patch independently and compare every requested
  /// field with SDK readback. A match alone is not an applied ACK.
  static bool matchesReviewedPatch({
    required Object? payload,
    required int currentRevision,
    required Map<String, Object?>? observed,
  }) {
    final patch = RemoteConfigPolicy.validate(payload, currentRevision);
    final snapshot = parse(observed);
    return patch.settings.entries.every((e) => snapshot[e.key] == e.value);
  }
}
