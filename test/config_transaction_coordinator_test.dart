import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/config_transaction_coordinator.dart';
import 'package:traccar_client/remote_config_review.dart';

const baseline = <String, Object>{
  'accuracy': 'highest', 'distance': 25, 'interval': 30, 'heartbeat': 0,
  'adaptive_tracking': true, 'sync_mode': 'instant', 'sync_batch_size': 25,
  'sync_batch_interval': 60, 'heartbeat_max_age': 300,
};

class FakePort implements ConfigTransactionPort {
  Map<String, Object> prefs = Map.of(baseline);
  Map<String, Object> sdk = Map.of(baseline);
  int epoch = 7;
  int revision = 1;
  bool consent = true;
  bool stopped = true;
  bool protected = true;
  ConfigPendingIntent? pending;
  final events = <String>[];
  String? fault;
  void Function()? afterStage;
  void Function()? afterPrefs;
  void Function()? afterSdk;

  @override
  Future<ConfigTransactionObservation> observe() async {
    events.add('observe');
    return ConfigTransactionObservation(epoch: epoch, revision: revision,
        consent: consent, explicitlyStopped: stopped,
        protectedStateUnchanged: protected, preferences: prefs, sdk: sdk);
  }

  @override
  Future<void> stage(ConfigPendingIntent intent) async {
    events.add('stage');
    if (pending != null) throw StateError('pending');
    pending = intent;
    if (fault == 'stage') throw StateError('lost stage response');
    afterStage?.call();
  }

  @override
  Future<void> writePreferences(Map<String, Object> patch) async {
    events.add('prefs');
    prefs.addAll(patch);
    if (fault == 'prefs') throw StateError('partial preferences');
    afterPrefs?.call();
  }

  @override
  Future<void> writeSdk(Map<String, Object> patch) async {
    events.add('sdk');
    sdk.addAll(patch);
    if (fault == 'sdk') throw StateError('lost SDK response');
    afterSdk?.call();
  }
}

RemoteConfigReview review({int interval = 60}) => RemoteConfigReview.begin(
    {'schema': 1, 'revision': 2, 'settings': {'interval': interval}},
    currentRevision: 1, scopeEpoch: 7, managementConsent: true,
    localSettings: baseline);

Future<ConfigTransactionOutcome> run(FakePort p, {
  RemoteConfigReview? decision, bool approved = true,
}) => ConfigTransactionCoordinator.execute(
    review: decision ?? review(), userApproved: approved, port: p);

void main() {
  test('stage first, verify each boundary, retain journal without ACK', () async {
    final p = FakePort();
    final decision = review();
    expect(await run(p, decision: decision), ConfigTransactionOutcome.targetObserved);
    expect(p.events, ['observe','stage','observe','prefs','observe','sdk','observe']);
    expect(p.pending!.baseline, baseline);
    expect(p.pending!.target, {...baseline, 'interval': 60});
    expect(p.prefs, p.sdk);
    expect(p.revision, 1);
    expect(decision.isClosed, isTrue);
    expect(await run(p, decision: decision), ConfigTransactionOutcome.rejected);
  });

  test('denial, no-op, active tracking, or inconsistent initial read never stage', () async {
    final denied = FakePort();
    expect(await run(denied, approved: false), ConfigTransactionOutcome.rejected);
    final noOp = FakePort();
    expect(await run(noOp, decision: review(interval: 30)), ConfigTransactionOutcome.noChange);
    for (final p in [
      FakePort()..stopped = false,
      FakePort()..consent = false,
      FakePort()..epoch = 8,
      FakePort()..protected = false,
      FakePort()..sdk['distance'] = 50,
    ]) {
      expect(await run(p), ConfigTransactionOutcome.rejected);
      expect(p.events, ['observe']);
    }
    expect(denied.pending, isNull);
    expect(noOp.pending, isNull);
  });

  test('ambiguous stage or partial write failure always keeps recovery required', () async {
    for (final fault in ['stage', 'prefs', 'sdk']) {
      final p = FakePort()..fault = fault;
      expect(await run(p), ConfigTransactionOutcome.recoveryRequired);
      expect(p.pending, isNotNull);
      expect(p.revision, 1);
      if (fault != 'sdk') expect(p.events, isNot(contains('sdk')));
      if (fault == 'stage') expect(p.events, isNot(contains('prefs')));
    }
  });

  test('scope change or revoked consent after stage blocks all mutation', () async {
    final p = FakePort();
    p.afterStage = () => p.epoch++;
    expect(await run(p), ConfigTransactionOutcome.recoveryRequired);
    expect(p.events, ['observe','stage','observe']);
    expect(p.pending, isNotNull);
  });

  test('invariant failure or partial readback after preferences blocks SDK', () async {
    final p = FakePort();
    p.afterPrefs = () => p.stopped = false;
    expect(await run(p), ConfigTransactionOutcome.recoveryRequired);
    expect(p.events, isNot(contains('sdk')));
    final q = FakePort();
    q.afterPrefs = () => q.prefs.remove('distance');
    expect(await run(q), ConfigTransactionOutcome.recoveryRequired);
    expect(q.events, isNot(contains('sdk')));
  });

  test('changed unrelated field after SDK is recovery required, not success', () async {
    final p = FakePort();
    p.afterSdk = () => p.sdk['heartbeat'] = 60;
    expect(await run(p), ConfigTransactionOutcome.recoveryRequired);
    expect(p.pending, isNotNull);
    expect(p.revision, 1);
  });

  test('existing pending intent cannot be overwritten by a second attempt', () async {
    final p = FakePort()..fault = 'stage';
    expect(await run(p), ConfigTransactionOutcome.recoveryRequired);
    final old = p.pending;
    p.fault = null;
    expect(await run(p), ConfigTransactionOutcome.recoveryRequired);
    expect(identical(p.pending, old), isTrue);
    expect(p.events, isNot(contains('prefs')));
  });
}
