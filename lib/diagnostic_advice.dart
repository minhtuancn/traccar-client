import 'device_diagnostics.dart';

/// Read-only observations, never an assertion of delivery or a permission
/// request. Unknown signals are not treated as failed checks.
enum DiagnosticAdvice {
  locationDisabled,
  locationPermissionMissing,
  backgroundPermissionMissing,
  networkNotValidated,
  insecureTransport,
  lowBattery,
  powerSaving,
  observationsIncomplete,
}

List<DiagnosticAdvice> diagnosticAdvice(DeviceDiagnostics d) => [
  if (d.locationEnabled == false) DiagnosticAdvice.locationDisabled,
  if (d.locationPermission == false) DiagnosticAdvice.locationPermissionMissing,
  if (d.backgroundPermission == false) DiagnosticAdvice.backgroundPermissionMissing,
  if (d.validatedNetwork == false) DiagnosticAdvice.networkNotValidated,
  if (d.secureServer == false) DiagnosticAdvice.insecureTransport,
  if (d.batteryPercent != null && d.batteryPercent! <= 20)
    DiagnosticAdvice.lowBattery,
  if (d.powerSaving == true) DiagnosticAdvice.powerSaving,
  if (d.tracking == null || d.locationEnabled == null ||
      d.locationPermission == null || d.backgroundPermission == null ||
      d.secureServer == null || d.validatedNetwork == null ||
      d.batteryPercent == null || d.powerSaving == null)
    DiagnosticAdvice.observationsIncomplete,
];
