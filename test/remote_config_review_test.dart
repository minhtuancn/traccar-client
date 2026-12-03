import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/remote_config_review.dart';

void main() {
  final local = <String, Object?>{
    'interval': 30, 'distance': 25, 'accuracy': 'highest',
    'tracking': false, 'id': 'synthetic',
  };
  final payload = <String, dynamic>{
    'schema': 1, 'revision': 2,
    'settings': <String, dynamic>{'interval': 60, 'distance': 25},
  };

  RemoteConfigReview begin({bool consent = true}) => RemoteConfigReview.begin(
      payload, currentRevision: 1, scopeEpoch: 7,
      managementConsent: consent, localSettings: local);

  Map<String, Object>? confirm(RemoteConfigReview review, {
    bool approved = true, bool consent = true, int revision = 1, int epoch = 7,
    Map<String, Object?>? settings,
  }) => review.confirm(userApproved: approved, managementConsent: consent,
      currentRevision: revision, scopeEpoch: epoch,
      localSettings: settings ?? local);

  test('explicit approval returns immutable reviewed patch without writes', () {
    final before = Map.of(local);
    final review = begin();
    expect(review.preview.changes.keys, ['interval']);
    final result = confirm(review);
    expect(result, {'interval': 60, 'distance': 25});
    expect(() => result!.clear(), throwsUnsupportedError);
    expect(local, before);
    expect(review.isClosed, isTrue);
    expect(confirm(review), isNull);
  });

  test('denial, cancellation and withdrawn consent cannot authorize a patch', () {
    expect(() => begin(consent: false), throwsStateError);
    expect(confirm(begin(), approved: false), isNull);
    expect(confirm(begin(), consent: false), isNull);
    final review = begin()..cancel();
    expect(confirm(review), isNull);
  });

  test('changed scope or applied revision invalidates confirmation', () {
    expect(confirm(begin(), epoch: 8), isNull);
    expect(confirm(begin(), revision: 2), isNull);
  });

  test('local edits conflict even for an originally unchanged requested field', () {
    for (final edited in [
      {...local, 'interval': 45},
      {...local, 'distance': 50},
    ]) {
      final review = begin();
      expect(confirm(review, settings: edited), isNull);
      expect(confirm(review), isNull);
    }
  });

  test('unrelated local settings remain untouched and payload is snapshotted', () {
    final review = begin();
    final settings = payload['settings'] as Map<String, dynamic>;
    settings['interval'] = 120;
    try {
      expect(confirm(review, settings: {...local, 'accuracy': 'low'}),
          {'interval': 60, 'distance': 25});
    } finally {
      settings['interval'] = 60;
    }
  });
}
