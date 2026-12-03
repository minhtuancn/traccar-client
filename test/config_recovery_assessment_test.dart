import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/config_recovery_assessment.dart';

void main() {
  final baseline = <String, Object?>{
    'accuracy': 'highest', 'distance': 25, 'interval': 30, 'heartbeat': 0,
    'adaptive_tracking': true, 'sync_mode': 'instant', 'sync_batch_size': 25,
    'sync_batch_interval': 60, 'heartbeat_max_age': 300,
  };
  final target = {...baseline, 'interval': 60};
  final patch = {'schema': 1, 'revision': 2, 'settings': {'interval': 60}};
  ConfigRecoveryState assess({
    int epoch = 7, int revision = 1, int baseRevision = 1,
    bool consent = true, bool stopped = true,
    bool missingStored = false, bool missingSdk = false,
    Map<String, Object?>? stored, Map<String, Object?>? sdk,
    Object? proposal,
  }) => ConfigRecoveryAssessment.assess(
    intentEpoch: 7, baseRevision: baseRevision, currentEpoch: epoch,
    currentRevision: revision, consent: consent, explicitlyStopped: stopped,
    baseline: baseline, payload: proposal ?? patch,
    preferences: missingStored ? null : (stored ?? baseline),
    sdk: missingSdk ? null : (sdk ?? baseline),
  );

  test('no mutation observed is distinct from an observed target', () {
    expect(assess(), ConfigRecoveryState.unchanged);
    expect(assess(stored: target, sdk: target), ConfigRecoveryState.targetObserved);
  });

  test('interruption between preference and SDK writes requires recovery', () {
    expect(assess(stored: target), ConfigRecoveryState.divergent);
    expect(assess(sdk: target), ConfigRecoveryState.divergent);
  });

  test('unrelated changed settings are not silently overwritten', () {
    final edited = {...target, 'heartbeat': 60};
    expect(assess(stored: edited, sdk: edited), ConfigRecoveryState.divergent);
  });

  test('revoked consent, changed scope/revision and active tracker block recovery', () {
    expect(assess(consent: false), ConfigRecoveryState.scopeChanged);
    expect(assess(epoch: 8), ConfigRecoveryState.scopeChanged);
    expect(assess(revision: 2), ConfigRecoveryState.scopeChanged);
    expect(assess(stopped: false), ConfigRecoveryState.trackerNotStopped);
  });

  test('malformed observations and forbidden proposals fail closed', () {
    expect(assess(sdk: {}), ConfigRecoveryState.invalid);
    expect(assess(proposal: {
      'schema': 1, 'revision': 2, 'settings': {'tracking': true},
    }), ConfigRecoveryState.invalid);
    expect(assess(stored: {...baseline, 'id': 'synthetic'}),
        ConfigRecoveryState.invalid);
  });

  test('missing preference or SDK snapshots are never assumed unchanged', () {
    expect(assess(missingStored: true), ConfigRecoveryState.invalid);
    expect(assess(missingSdk: true), ConfigRecoveryState.invalid);
    expect(assess(missingStored: true, missingSdk: true),
        ConfigRecoveryState.invalid);
  });

  test('invalid scope and revision numbers fail closed before comparison', () {
    for (final invalid in [-1, 9007199254740992]) {
      expect(assess(epoch: invalid), ConfigRecoveryState.invalid);
      expect(assess(revision: invalid), ConfigRecoveryState.invalid);
      expect(assess(baseRevision: invalid), ConfigRecoveryState.invalid);
    }
  });

  test('no-op does not become an applied acknowledgement', () {
    expect(assess(proposal: {
      'schema': 1, 'revision': 2, 'settings': {'interval': 30},
    }), ConfigRecoveryState.unchanged);
  });
}
