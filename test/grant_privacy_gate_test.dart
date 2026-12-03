import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/admin_authorization.dart';
import 'package:traccar_client/grant_privacy_gate.dart';
import 'package:traccar_client/l10n/app_localizations.dart';
import 'package:traccar_client/owned_dialog.dart';
import 'package:traccar_client/settings_locked_view.dart';
import 'package:traccar_client/zalgps_theme.dart';

void main() {
  late Duration now;
  late AdminAuthorization auth;
  late ValueNotifier<int> changes;
  AdminGrant? grant;
  var builds = 0;
  var dialogReturned = false;

  setUp(() {
    now = Duration.zero;
    auth = AdminAuthorization(now: () => now);
    changes = ValueNotifier(0);
    grant = null;
    builds = 0;
    dialogReturned = false;
  });

  Widget app() => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: ZalGpsTheme.build(Brightness.light),
    home: GrantPrivacyGate(
      changes: changes,
      remaining: () => auth.remaining(grant, AdminScope.settings),
      locked: (_) => SettingsLockedView(
        busy: false,
        onUnlock: () {
          grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation);
          changes.value++;
        },
      ),
      unlocked: (_) {
        builds++;
        return Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (context) =>
            Scaffold(body: Column(children: [
              const Text('private.example.test'),
              TextButton(
                onPressed: () async {
                  await showOwnedDialog<void>(
                    context: context,
                    builder: (_) => const AlertDialog(content: Text('Private editor')),
                  );
                  dialogReturned = true;
                },
                child: const Text('Open editor'),
              ),
            ])),
          ),
        );
      },
    ),
  );

  testWidgets('no grant never builds private settings; explicit unlock builds them',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Settings locked'), findsOneWidget);
    expect(builds, 0);
    expect(find.text('private.example.test', skipOffstage: false), findsNothing);
    await tester.tap(find.text('Unlock settings'));
    await tester.pumpAndSettle();
    expect(find.text('private.example.test'), findsOneWidget);
  });

  testWidgets('expiry removes nested editor and completes its future',
      (tester) async {
    grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    expect(find.text('Private editor'), findsOneWidget);
    now += const Duration(minutes: 3);
    await tester.pump(const Duration(minutes: 3));
    await tester.pumpAndSettle();
    expect(find.text('Settings locked'), findsOneWidget);
    expect(find.text('Private editor', skipOffstage: false), findsNothing);
    expect(find.text('private.example.test', skipOffstage: false), findsNothing);
    expect(dialogReturned, isTrue);
  });

  testWidgets('background and resume cannot reveal an old grant',
      (tester) async {
    grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    auth.setForeground(false);
    changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('private.example.test', skipOffstage: false), findsNothing);
    auth.setForeground(true);
    changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('Settings locked'), findsOneWidget);
    await tester.tap(find.text('Unlock settings'));
    await tester.pumpAndSettle();
    expect(find.text('private.example.test'), findsOneWidget);
  });

  testWidgets('revocation removes all protected settings without reopening',
      (tester) async {
    grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    auth.revokeAll();
    changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('Settings locked'), findsOneWidget);
    expect(find.text('private.example.test', skipOffstage: false), findsNothing);
  });
}
