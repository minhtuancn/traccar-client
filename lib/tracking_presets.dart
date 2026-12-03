import 'remote_config_policy.dart';
import 'tracking_defaults.dart';

enum TrackingPreset { balanced, vehicle, motorcycle, walking, stationary, batterySaver }

/// Suggested starting points, not measured GPS cadence or battery promises.
/// Never includes identity, endpoint, permissions, buffering or Start.
abstract final class TrackingPresets {
  static Map<String, Object> values(TrackingPreset preset) {
    final (interval, distance, heartbeat, accuracy, syncMode) = switch (preset) {
      TrackingPreset.balanced => (TrackingDefaults.interval,
        TrackingDefaults.distance, TrackingDefaults.heartbeat,
        TrackingDefaults.accuracy, TrackingDefaults.syncMode),
      TrackingPreset.vehicle => (15, 25, 300, 'high', 'instant'),
      TrackingPreset.motorcycle => (20, 20, 300, 'high', 'instant'),
      TrackingPreset.walking => (30, 15, 600, 'high', 'instant'),
      TrackingPreset.stationary => (300, 100, 900, 'medium', 'batch'),
      TrackingPreset.batterySaver => (120, 100, 900, 'low', 'batch'),
    };
    return RemoteConfigPolicy.validate({
      'schema': 1, 'revision': 1, 'settings': {
        'interval': interval, 'distance': distance, 'heartbeat': heartbeat,
        'accuracy': accuracy, 'sync_mode': syncMode,
      },
    }, 0).settings;
  }

  static bool supportsBuffer(Map<String, Object> values, {required bool bufferEnabled}) =>
      values['sync_mode'] == 'instant' || bufferEnabled;
}
