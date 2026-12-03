// Separate unsigned simulator target; never the release app entrypoint.
// No Preferences, tracker, Firebase or enrollment initialization.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:traccar_client/device_dashboard_screen.dart';
import 'package:traccar_client/device_diagnostics.dart';
import 'package:traccar_client/l10n/app_localizations.dart';
import 'package:traccar_client/zalgps_theme.dart';

class PreviewDiagnostics implements TrackingDiagnosticsPort {
  PreviewDiagnostics(this.snapshot);
  final DeviceDiagnostics snapshot;

  @override
  Future<DeviceDiagnostics> read() async => snapshot;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode || !Platform.isIOS) {
    throw StateError('Debug iOS simulator preview only');
  }
  const channel = MethodChannel('zalgps/device_info');
  final raw = await channel.invokeMapMethod<String, Object?>('diagnostics')
      .timeout(const Duration(seconds: 15));
  if (raw == null || raw['previewPluginRegistrationSkipped'] != true) {
    throw StateError('Isolated preview mode not confirmed');
  }
  for (final key in ['locationPermission', 'backgroundPermission',
      'locationEnabled', 'powerSaving']) {
    if (raw[key] is! bool) throw StateError('Missing native observation');
  }
  if (raw.containsKey('validatedNetwork')) {
    throw StateError('Unexpected network validation claim');
  }
  final battery = raw['batteryPercent'];
  if (battery != null && (battery is! int || battery < 0 || battery > 100)) {
    throw StateError('Invalid battery observation');
  }
  // Explicit synthetic tracking and transport flags. Other observations
  // come from the real read-only simulator channel, not a live fleet.
  final snapshot = DeviceDiagnostics.fromNative(raw,
      tracking: false, secureServer: true);
  runApp(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ZalGpsTheme.build(Brightness.light),
    darkTheme: ZalGpsTheme.build(Brightness.dark),
    home: DeviceDashboardScreen(port: PreviewDiagnostics(snapshot)),
  ));
  await WidgetsBinding.instance.endOfFrame;
  await Future<void>.delayed(const Duration(seconds: 1));
  await WidgetsBinding.instance.endOfFrame;
  // Only a synthetic proof-of-render marker, no identifiers or raw telemetry.
  final brightness = WidgetsBinding.instance.platformDispatcher.platformBrightness.name;
  final marker = File('${Directory.systemTemp.path}/zalgps-preview-ready.json');
  final staged = File('${marker.path}.tmp');
  await staged.writeAsString(jsonEncode({
    'nativeDiagnosticsValidated': true,
    'frameCompleted': true,
    'appearance': brightness,
    'syntheticTrackingAndTransport': true,
  }), flush: true);
  await staged.rename(marker.path);
}
