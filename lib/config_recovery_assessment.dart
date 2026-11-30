import 'configured_settings_reader.dart';
import 'remote_config_policy.dart';

enum ConfigRecoveryState {
  invalid,
  scopeChanged,
  trackerNotStopped,
  unchanged,
  targetObserved,
  divergent,
}

/// Classify a pending intent after interruption. Observations alone cannot
/// establish a durable commit, authorize mutation, or generate an ACK.
class ConfigRecoveryAssessment {
  static ConfigRecoveryState assess({
    required int intentEpoch,
    required int baseRevision,
    required int currentEpoch,
    required int currentRevision,
    required bool consent,
    required bool explicitlyStopped,
    required Map<String, Object?> baseline,
    required Object? payload,
    required Map<String, Object?>? preferences,
    required Map<String, Object?>? sdk,
  }) {
    const maxRevision = 9007199254740991;
    if (intentEpoch < 0 || currentEpoch < 0 ||
        intentEpoch > maxRevision || currentEpoch > maxRevision ||
        baseRevision < 0 || currentRevision < 0 ||
        baseRevision > maxRevision || currentRevision > maxRevision) {
      return ConfigRecoveryState.invalid;
    }
    if (!consent || currentEpoch != intentEpoch ||
        currentRevision != baseRevision) {
      return ConfigRecoveryState.scopeChanged;
    }
    if (!explicitlyStopped) return ConfigRecoveryState.trackerNotStopped;
    try {
      final before = ConfiguredSettingsReader.parse(baseline);
      final reviewed = RemoteConfigPolicy.validate(payload, baseRevision);
      final target = {...before, ...reviewed.settings};
      final stored = ConfiguredSettingsReader.parse(preferences);
      final configured = ConfiguredSettingsReader.parse(sdk);
      bool same(Map<String, Object> a, Map<String, Object> b) =>
          a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
      // A no-op proposal matches both; classify as unchanged, not applied.
      if (same(stored, before) && same(configured, before)) {
        return ConfigRecoveryState.unchanged;
      }
      if (same(stored, target) && same(configured, target)) {
        return ConfigRecoveryState.targetObserved;
      }
      return ConfigRecoveryState.divergent;
    } on FormatException {
      return ConfigRecoveryState.invalid;
    }
  }
}
