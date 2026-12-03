import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/device_dashboard_screen.dart';
import 'package:traccar_client/device_diagnostics.dart';
import 'package:traccar_client/l10n/app_localizations.dart';

class FakeDiagnostics implements TrackingDiagnosticsPort {
  @override
  Future<DeviceDiagnostics> read() async => const DeviceDiagnostics(
    tracking: false, secureServer: true, batteryPercent: 42,
    locationPermission: false, validatedNetwork: false,
  );
}

void main() {
  testWidgets('read-only dashboard reports observations without inventing queue', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DeviceDashboardScreen(port: FakeDiagnostics()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Device diagnostics'), findsOneWidget);
    expect(find.text('HTTPS'), findsOneWidget);
    expect(find.text('Off'), findsWidgets);
    expect(find.text('Unknown'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Battery level'), 250);
    expect(find.text('42%'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('What to check'), 200);
    expect(find.text('What to check'), findsOneWidget);
    expect(find.textContaining('Location permission is not granted'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
