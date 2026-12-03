import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/l10n/app_localizations.dart';
import 'package:traccar_client/startup_recovery_screen.dart';

void main() {
  testWidgets('restricted startup offers Stop but no settings or Start', (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: StartupRecoveryScreen(stop: () async { calls++; }),
    ));
    expect(find.text('Configuration recovery required'), findsOneWidget);
    expect(find.text('Change settings'), findsNothing);
    expect(find.text('Start service'), findsNothing);
    await tester.tap(find.text('Stop service'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.textContaining('Tracking state has not been independently verified'), findsOneWidget);
  });
  testWidgets('native stop failure is explicitly unconfirmed', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: StartupRecoveryScreen(stop: () async {
        throw PlatformException(code: 'tracking_stop_unconfirmed');
      }),
    ));
    await tester.tap(find.text('Stop service'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not confirm tracking has stopped'), findsOneWidget);
  });
}
