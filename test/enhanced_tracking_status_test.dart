import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/enhanced_tracking_service.dart';

void main() {
  final valid = <String, Object?>{
    'profile': 'stationary',
    'syncMode': 'batch',
    'adaptiveEnabled': true,
    'pendingPositionCount': 12,
    'lastSuccessfulSyncMillis': 1700000000000,
  };

  test('preserves actual native queue and last sync values', () {
    final status = EnhancedTrackingStatus.fromNative(valid);
    expect(status.pendingPositionCount, 12);
    expect(status.lastSuccessfulSyncMillis, 1700000000000);
    expect(status.profile, 'stationary');
    expect(status.syncMode, 'batch');
    expect(status.adaptiveEnabled, isTrue);
  });

  test('zero queue is accepted only when explicitly measured', () {
    final status = EnhancedTrackingStatus.fromNative({
      ...valid, 'pendingPositionCount': 0, 'lastSuccessfulSyncMillis': null,
    });
    expect(status.pendingPositionCount, 0);
    expect(status.lastSuccessfulSyncMillis, isNull);
  });

  test('missing tracker or queue fields cannot masquerade as healthy', () {
    expect(() => EnhancedTrackingStatus.fromNative(null), throwsFormatException);
    for (final key in valid.keys) {
      final incomplete = {...valid}..remove(key);
      expect(() => EnhancedTrackingStatus.fromNative(incomplete), throwsFormatException);
    }
  });

  test('malformed native values are rejected without silently rounding', () {
    for (final change in <Map<String, Object?>>[
      {'profile': ''}, {'syncMode': 'unknown'}, {'adaptiveEnabled': 1},
      {'pendingPositionCount': -1}, {'pendingPositionCount': 1.5},
      {'pendingPositionCount': '0'}, {'lastSuccessfulSyncMillis': -1},
      {'lastSuccessfulSyncMillis': '1700000000000'},
      {'lastSuccessfulSyncMillis': 8640000000000001},
    ]) {
      expect(() => EnhancedTrackingStatus.fromNative({...valid, ...change}),
          throwsFormatException);
    }
  });
}
