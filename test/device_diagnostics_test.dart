import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/device_diagnostics.dart';

void main() {
  test('unavailable data does not become healthy or empty', () {
    final d = DeviceDiagnostics.fromNative(null);
    expect(d.tracking, isNull);
    expect(d.enhanced, isNull);
    expect(d.batteryPercent, isNull);
    expect(d.validatedNetwork, isNull);
    expect(d.locationPermission, isNull);
  });

  test('zero battery and false observations are distinct from unknown', () {
    final d = DeviceDiagnostics.fromNative({
      'batteryPercent': 0, 'locationPermission': false,
      'backgroundPermission': true, 'validatedNetwork': false,
      'locationEnabled': true, 'powerSaving': false,
    }, tracking: false);
    expect(d.batteryPercent, 0);
    expect(d.tracking, isFalse);
    expect(d.locationPermission, isFalse);
    expect(d.backgroundPermission, isTrue);
    expect(d.validatedNetwork, isFalse);
    expect(d.powerSaving, isFalse);
  });

  test('wrong types and out-of-range telemetry remain unknown', () {
    final d = DeviceDiagnostics.fromNative({
      'batteryPercent': 101, 'validatedNetwork': 'true',
      'locationPermission': 1, 'powerSaving': null,
    });
    expect(d.batteryPercent, isNull);
    expect(d.validatedNetwork, isNull);
    expect(d.locationPermission, isNull);
    expect(d.powerSaving, isNull);
  });

  test('URL classification does not claim reachability', () {
    expect(DeviceDiagnostics.serverUsesHttps('https://example.invalid/'), isTrue);
    expect(DeviceDiagnostics.serverUsesHttps('http://example.invalid/'), isFalse);
    for (final value in [null, '', 'not a url', 'https://', 'file:///tmp/a']) {
      expect(DeviceDiagnostics.serverUsesHttps(value), isNull);
    }
  });
  test('partial iOS observation leaves unsupported delivery and network unknown', () {
    final d = DeviceDiagnostics.fromNative({
      'locationPermission': true, 'backgroundPermission': false,
      'locationEnabled': true, 'powerSaving': false,
    }, tracking: false, secureServer: true);
    expect(d.locationPermission, isTrue);
    expect(d.backgroundPermission, isFalse);
    expect(d.locationEnabled, isTrue);
    expect(d.powerSaving, isFalse);
    expect(d.batteryPercent, isNull);
    expect(d.validatedNetwork, isNull);
    expect(d.enhanced, isNull);
  });
}
