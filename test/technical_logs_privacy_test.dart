import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/admin_authorization.dart';
import 'package:traccar_client/l10n/app_localizations.dart';
import 'package:traccar_client/technical_logs_screen.dart';

void main() {
  testWidgets('a foreign grant cannot build raw log content or export controls',
      (tester) async {
    final other = AdminAuthorization(now: () => Duration.zero);
    final grant = other.issue(AdminScope.logs, authenticatedGeneration: other.generation)!;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: TechnicalLogsScreen(grant: grant),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Technical logs are locked. Return to device status and authorize again.'),
        findsOneWidget);
    expect(find.byIcon(Icons.share), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(find.byType(ListView), findsNothing);
  });

  test('public status does not fetch, export or clear raw logs', () {
    final source = File('lib/status_screen.dart').readAsStringSync();
    expect(source, isNot(contains('.getLogs(')));
    expect(source, isNot(contains('.clearLogs(')));
    expect(source, isNot(contains('SharePlus')));
    expect(source, contains('PasswordService.authorize(context, AdminScope.logs)'));
  });
}
