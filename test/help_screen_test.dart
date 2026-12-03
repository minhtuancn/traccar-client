import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/help_screen.dart';
import 'package:traccar_client/l10n/app_localizations.dart';

Widget app({required bool android, Locale locale = const Locale('en'),
    Future<void> Function()? onComplete}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(builder: (context) => Scaffold(body: Center(
    child: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(
      builder: (_) => HelpScreen(android: android, onComplete: onComplete),
    )), child: const Text('Open guide')),
  ))),
);

void main() {
  testWidgets('Android guide is read-only until explicit completion', (tester) async {
    var completed = 0;
    await tester.pumpWidget(app(android: true, onComplete: () async { completed++; }));
    await tester.tap(find.text('Open guide'));
    await tester.pumpAndSettle();
    expect(find.text('Get started with ZalGPS'), findsOneWidget);
    await tester.tap(find.text('1. Device registration'));
    await tester.pumpAndSettle();
    expect(find.textContaining('activation code issued'), findsOneWidget);
    expect(completed, 0);
    await tester.scrollUntilVisible(find.text('Mark guide as read'), 200);
    await tester.tap(find.text('Mark guide as read'));
    await tester.pumpAndSettle();
    expect(completed, 1);
    expect(find.text('Open guide'), findsOneWidget);
  });

  testWidgets('iOS guide states missing QR support, no completion on ordinary help', (tester) async {
    await tester.pumpWidget(app(android: false));
    await tester.tap(find.text('Open guide'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1. Device registration'));
    await tester.pumpAndSettle();
    expect(find.textContaining('not yet supported on iOS'), findsOneWidget);
    expect(find.textContaining('activation code issued'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vietnamese help renders without layout exception', (tester) async {
    await tester.pumpWidget(app(android: true, locale: const Locale('vi')));
    await tester.tap(find.text('Open guide'));
    await tester.pumpAndSettle();
    expect(find.text('Trợ giúp và hướng dẫn'), findsOneWidget);
    expect(find.text('Bắt đầu với ZalGPS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
