import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/remote_config_preview.dart';

void main() {
  test('preview is limited to changed reviewed fields and does not mutate local state', () {
    final local = <String, Object?>{
      'accuracy': 'highest', 'interval': 30, 'heartbeat': 0,
      'id': 'synthetic-id', 'url': 'https://example.invalid/',
      'tracking': false, 'buffer': true,
    };
    final before = Map<String, Object?>.of(local);
    final result = RemoteConfigPreview.create({
      'schema': 1, 'revision': 2, 'settings': {'interval': 60, 'distance': 25},
    }, 1, local);
    expect(result.revision, 2);
    expect(result.changes.keys, unorderedEquals(['interval', 'distance']));
    expect(result.changes['interval'], (before: 30, after: 60));
    expect(result.changes['distance'], (before: null, after: 25));
    expect(local, before);
    expect(() => result.changes.clear(), throwsUnsupportedError);
  });

  test('identical values produce no changes and revision remains visible', () {
    final result = RemoteConfigPreview.create({
      'schema': 1, 'revision': 2, 'settings': {'interval': 30},
    }, 1, {'interval': 30});
    expect(result.changes, isEmpty);
    expect(result.revision, 2);
  });

  test('rejects forbidden fields, out-of-policy values and stale revision', () {
    for (final settings in [
      {'tracking': true}, {'id': 'other'}, {'accuracy': 'highest'}, {'heartbeat': 0},
    ]) {
      expect(() => RemoteConfigPreview.create({
        'schema': 1, 'revision': 2, 'settings': settings,
      }, 1, {}), throwsFormatException);
    }
    expect(() => RemoteConfigPreview.create({
      'schema': 1, 'revision': 1, 'settings': {'interval': 30},
    }, 1, {}), throwsFormatException);
  });
}
