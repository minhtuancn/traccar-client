import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/client_policy.dart';
import 'package:traccar_client/client_policy_screen.dart';
import 'package:traccar_client/l10n/app_localizations.dart';

void main() {
  testWidgets('public policy shows count, not individual fields or configuration values', (tester) async {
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
    await tester.scrollUntilVisible(find.text('Administrator details'), 150);
    expect(find.text('Locked configuration fields'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('url', skipOffstage: false), findsNothing);
    expect(find.text('Server URL', skipOffstage: false), findsNothing);
    expect(find.text('Lock details', skipOffstage: false), findsNothing);
    expect(find.text('No ZalGPS field locks observed'), findsNothing);
  });
  testWidgets('refresh removes stale observed restrictions until read completes', (tester) async {
    final pending = Completer<ClientPolicy>();
    var reads = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ClientPolicyScreen(read: () {
        if (reads++ == 0) {
          return Future.value(ClientPolicy.parse({
            'deviceOwner': false, 'profileOwner': false, 'locks': {'url': true},
          }));
        }
        return pending.future;
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Locked configuration fields'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh diagnostics'));
    await tester.pump();
    expect(find.text('Locked configuration fields', skipOffstage: false), findsNothing);
    expect(find.text('Administrator details', skipOffstage: false), findsNothing);
    pending.complete(ClientPolicy.unavailable());
    await tester.pumpAndSettle();
    expect(find.text('Unavailable; configuration edits denied on Android'), findsOneWidget);
  });

  testWidgets('all allowlisted field names have localized labels', (tester) async {
    for (final locale in [const Locale('en'), const Locale('vi')]) {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          final s = AppLocalizations.of(context)!;
          return SingleChildScrollView(child: Column(children: [
            for (final field in ClientPolicy.fields)
              Text(policyFieldLabel(s, field)),
          ]));
        }),
      ));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Column).first);
      final s = AppLocalizations.of(context)!;
      final labels = ClientPolicy.fields.map((field) => policyFieldLabel(s, field));
      expect(labels.every((label) => label.isNotEmpty && label != s.dashboardUnknown), isTrue);
      expect(labels.toSet().length, ClientPolicy.fields.length);
      expect(policyFieldLabel(s, 'unexpected_key'), s.dashboardUnknown);
    }
  });
  testWidgets('failed refresh does not expose stale field count or crash', (tester) async {
    var reads = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ClientPolicyScreen(read: () {
        if (reads++ == 0) {
          return Future.value(ClientPolicy.parse({
            'deviceOwner': false, 'profileOwner': false, 'locks': {'url': true},
          }));
        }
        throw StateError('policy unavailable');
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Locked configuration fields'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh diagnostics'));
    await tester.pumpAndSettle();
    expect(find.text('Unavailable; configuration edits denied on Android'), findsOneWidget);
    expect(find.text('Locked configuration fields', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('superseded policy read cannot overwrite the newer observation', (tester) async {
    final old = Completer<ClientPolicy>();
    final latest = Completer<ClientPolicy>();
    var reads = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ClientPolicyScreen(read: () => reads++ == 0 ? old.future : latest.future),
    ));
    await tester.pump();
    await tester.tap(find.byTooltip('Refresh diagnostics'));
    await tester.pump();
    latest.complete(ClientPolicy.unavailable());
    await tester.pumpAndSettle();
    old.complete(ClientPolicy.parse({
      'deviceOwner': false, 'profileOwner': false, 'locks': {'url': true},
    }));
    await tester.pumpAndSettle();
    expect(find.text('Unavailable; configuration edits denied on Android'), findsOneWidget);
    expect(find.text('Locked configuration fields', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
