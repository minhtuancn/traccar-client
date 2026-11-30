import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/config_consistency_status.dart';

void main() {
  const local = <String, Object?>{
    'accuracy': 'highest', 'distance': 25, 'interval': 30, 'heartbeat': 0,
    'adaptive_tracking': true, 'sync_mode': 'instant', 'sync_batch_size': 25,
    'sync_batch_interval': 60, 'heartbeat_max_age': 300,
  };

  test('all nine observed values match including legacy local settings', () {
    expect(ConfigConsistencyStatus.compare(local, local),
        ConfigConsistencyStatus.matched);
  });

  test('different configured values are visible, not normalized away', () {
    expect(ConfigConsistencyStatus.compare(local, {...local, 'interval': 60}),
        ConfigConsistencyStatus.different);
    expect(ConfigConsistencyStatus.compare(local, {...local, 'heartbeat': 60}),
        ConfigConsistencyStatus.different);
  });

  test('missing or malformed observations are unknown, not healthy', () {
    expect(ConfigConsistencyStatus.compare(null, local),
        ConfigConsistencyStatus.unknown);
    expect(ConfigConsistencyStatus.compare(local, null),
        ConfigConsistencyStatus.unknown);
    for (final key in local.keys) {
      expect(ConfigConsistencyStatus.compare({...local}..remove(key), local),
          ConfigConsistencyStatus.unknown);
    }
    expect(ConfigConsistencyStatus.compare({...local, 'interval': 30.0}, local),
        ConfigConsistencyStatus.unknown);
  });
}
