import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/client_policy.dart';
import 'package:traccar_client/client_policy_screen.dart';
import 'package:traccar_client/l10n/app_localizations.dart';

void main() {
  testWidgets('observed policy shows locked fields without claiming device ownership', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ClientPolicyScreen(read: () async => ClientPolicy.parse({
        'deviceOwner': false, 'profileOwner': false, 'locks': {'url': true},
      })),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Configuration policy'), findsOneWidget);
    expect(find.text('Observed'), findsOneWidget);
    expect(find.text('Off'), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text('url'), 150);
    expect(find.text('url'), findsOneWidget);
    expect(find.text('No ZalGPS field locks observed'), findsNothing);
  });
}
