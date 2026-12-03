import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/tracking_defaults.dart';
import 'package:traccar_client/tracking_presets.dart';

void main() {
  test('all six presets contain only approved tuning fields and are immutable', () {
    expect(TrackingPreset.values.length, 6);
    for (final preset in TrackingPreset.values) {
      final values = TrackingPresets.values(preset);
      expect(values.keys.toSet(), {'interval', 'distance', 'heartbeat', 'accuracy', 'sync_mode'});
      expect(() => values['id'] = 'other', throwsUnsupportedError);
    }
  });

  test('balanced uses the same fresh-install defaults', () {
    final values = TrackingPresets.values(TrackingPreset.balanced);
    expect(values, {
      'interval': TrackingDefaults.interval,
      'distance': TrackingDefaults.distance,
      'heartbeat': TrackingDefaults.heartbeat,
      'accuracy': TrackingDefaults.accuracy,
      'sync_mode': TrackingDefaults.syncMode,
    });
  });

  test('batch requires buffer and does not silently enable it', () {
    expect(TrackingPresets.supportsBuffer(TrackingPresets.values(TrackingPreset.batterySaver),
      bufferEnabled: false), isFalse);
    expect(TrackingPresets.supportsBuffer(TrackingPresets.values(TrackingPreset.stationary),
      bufferEnabled: true), isTrue);
    expect(TrackingPresets.supportsBuffer(TrackingPresets.values(TrackingPreset.balanced),
      bufferEnabled: false), isTrue);
    expect(TrackingPresets.supportsBuffer({'sync_mode': 'offline'},
      bufferEnabled: false), isFalse);
  });
}
