import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/configured_settings_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('traccar_client/enhanced_tracking');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final local = <String, Object?>{
    'accuracy': 'highest', 'distance': 25, 'interval': 30, 'heartbeat': 0,
    'adaptive_tracking': true, 'sync_mode': 'instant', 'sync_batch_size': 25,
    'sync_batch_interval': 60, 'heartbeat_max_age': 300,
  };
  final patch = {
    'schema': 1, 'revision': 2, 'settings': {'interval': 60, 'distance': 25},
  };

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('readback is a single read-only native invocation', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      expect(call.arguments, isNull);
      return local;
    });
    final observed = await ConfiguredSettingsReader.read();
    expect(observed, local);
    expect(calls, ['getConfiguredSettings']);
    expect(() => observed.clear(), throwsUnsupportedError);
  });

  test('matches every requested setting and preserves unrelated local values', () {
    expect(ConfiguredSettingsReader.matchesReviewedPatch(
      payload: patch, currentRevision: 1, observed: local,
    ), isFalse);
    expect(ConfiguredSettingsReader.matchesReviewedPatch(
      payload: patch, currentRevision: 1, observed: {...local, 'interval': 60},
    ), isTrue);
    expect(ConfiguredSettingsReader.matchesReviewedPatch(
      payload: patch, currentRevision: 1,
      observed: {...local, 'interval': 60, 'distance': 50},
    ), isFalse);
  });

  test('missing or malformed readback fails closed', () {
    expect(() => ConfiguredSettingsReader.parse(null), throwsFormatException);
    for (final key in local.keys) {
      expect(() => ConfiguredSettingsReader.parse({...local}..remove(key)),
          throwsFormatException);
    }
    for (final change in <Map<String, Object?>>[
      {'interval': 30.0}, {'distance': -1}, {'heartbeat': null},
      {'adaptive_tracking': 1}, {'accuracy': 'other'}, {'sync_mode': 'other'},
      {'id': 'synthetic'}, {'url': 'https://example.invalid/'},
    ]) {
      expect(() => ConfiguredSettingsReader.parse({...local, ...change}),
          throwsFormatException);
    }
  });

  test('forbidden or stale proposal cannot pass readback verification', () {
    expect(() => ConfiguredSettingsReader.matchesReviewedPatch(
      payload: patch, currentRevision: 2, observed: local,
    ), throwsFormatException);
    expect(() => ConfiguredSettingsReader.matchesReviewedPatch(
      payload: {'schema': 1, 'revision': 2, 'settings': {'tracking': true}},
      currentRevision: 1, observed: local,
    ), throwsFormatException);
  });

  test('native unavailability propagates without invented defaults', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'not_initialized');
    });
    await expectLater(ConfiguredSettingsReader.read(), throwsA(isA<PlatformException>()));
  });
}
