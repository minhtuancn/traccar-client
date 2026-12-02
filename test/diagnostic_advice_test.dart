import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/device_diagnostics.dart';
import 'package:traccar_client/diagnostic_advice.dart';

void main() {
  test('unknown observation is not a failed check', () {
    expect(diagnosticAdvice(const DeviceDiagnostics()),
        [DiagnosticAdvice.observationsIncomplete]);
  });

  test('explicit observations yield bounded advice, without starting tracking', () {
    expect(diagnosticAdvice(const DeviceDiagnostics(
      tracking: false, secureServer: false, locationPermission: false,
      backgroundPermission: false, locationEnabled: false,
      validatedNetwork: false, batteryPercent: 20, powerSaving: true,
    )), [
      DiagnosticAdvice.locationDisabled,
      DiagnosticAdvice.locationPermissionMissing,
      DiagnosticAdvice.backgroundPermissionMissing,
      DiagnosticAdvice.networkNotValidated,
      DiagnosticAdvice.insecureTransport,
      DiagnosticAdvice.lowBattery,
      DiagnosticAdvice.powerSaving,
    ]);
  });

  test('stopped tracking and normal observations do not imply a problem', () {
    expect(diagnosticAdvice(const DeviceDiagnostics(
      tracking: false, secureServer: true, locationPermission: true,
      backgroundPermission: true, locationEnabled: true,
      validatedNetwork: true, batteryPercent: 21, powerSaving: false,
    )), isEmpty);
  });
}
