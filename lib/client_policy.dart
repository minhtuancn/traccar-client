/// Observation of OS-delivered app restrictions. Ownership of ZalGPS itself
/// is not proof of who configured the restrictions or of full MDM coverage.
enum PolicyAvailability { observed, unavailable, unsupported }

class ConfigurationPolicyDenied implements Exception {
  const ConfigurationPolicyDenied();
}

class ClientPolicy {
  ClientPolicy._(this.availability, this.deviceOwner, this.profileOwner,
      Set<String> lockedFields) : lockedFields = Set.unmodifiable(lockedFields);

  static const fields = <String>{
    'id', 'url', 'accuracy', 'interval', 'distance', 'angle', 'heartbeat',
    'buffer', 'wakelock', 'stop_detection', 'prefer_platform_providers',
    'adaptive_tracking', 'sync_mode', 'sync_batch_size',
    'sync_batch_interval', 'heartbeat_max_age',
  };

  final PolicyAvailability availability;
  final bool? deviceOwner;
  final bool? profileOwner;
  final Set<String> lockedFields;

  factory ClientPolicy.unavailable() =>
      ClientPolicy._(PolicyAvailability.unavailable, null, null, {});
  factory ClientPolicy.unsupported() =>
      ClientPolicy._(PolicyAvailability.unsupported, null, null, {});

  static ClientPolicy parse(Map<String, Object?>? raw) {
    if (raw == null || raw['deviceOwner'] is! bool ||
        raw['profileOwner'] is! bool || raw['locks'] is! Map) {
      return ClientPolicy.unavailable();
    }
    final locks = raw['locks'] as Map;
    if (locks.keys.any((key) => key is! String || !fields.contains(key)) ||
        locks.values.any((value) => value is! bool)) {
      return ClientPolicy.unavailable();
    }
    return ClientPolicy._(PolicyAvailability.observed,
      raw['deviceOwner'] as bool, raw['profileOwner'] as bool,
      {for (final entry in locks.entries)
        if (entry.value == true) entry.key as String});
  }

  /// Only config edits are guarded. No authority over Start/Stop, OS
  /// permissions, appearance, privacy indicators or emergency actions.
  bool permits(Iterable<String> keys) {
    if (availability == PolicyAvailability.unavailable) return false;
    return keys.every((key) => fields.contains(key) && !lockedFields.contains(key));
  }

  void require(Iterable<String> keys) {
    if (!permits(keys)) throw const ConfigurationPolicyDenied();
  }
}
