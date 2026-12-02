import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quick_actions/quick_actions.dart';

import 'geolocation_service.dart';
import 'admin_authorization.dart';
import 'password_service.dart';
import 'main.dart';
import 'l10n/app_localizations.dart';

class QuickActionsInitializer extends StatefulWidget {
  const QuickActionsInitializer({super.key});

  @override
  State<QuickActionsInitializer> createState() => _QuickActionsInitializerState();
}

class _QuickActionsInitializerState extends State<QuickActionsInitializer> {
  final QuickActions quickActions = QuickActions();

  @override
  void initState() {
    super.initState();
    quickActions.initialize((shortcutType) async {
      FirebaseCrashlytics.instance.log('quick_action: $shortcutType');
      try {
        switch (shortcutType) {
          case 'start':
            final expectedStopEpoch = GeolocationService.stopEpoch;
            final authContext = navigatorKey.currentContext;
            if (authContext == null) return;
            final grant = await PasswordService.authorize(authContext, AdminScope.start);
            try {
              if (grant == null || !mounted || !authContext.mounted) return;
              await GeolocationService.start(grant: grant, expectedStopEpoch: expectedStopEpoch);
            } finally {
              PasswordService.revoke(grant);
            }
          case 'stop':
            await GeolocationService.stop();
          case 'sos':
            await GeolocationService.requestPosition(alarm: 'sos');
        }
      } on PlatformException catch (error) {
        final context = navigatorKey.currentContext;
        if (error.code == 'configuration_recovery_hold' &&
            context != null && context.mounted) {
          messengerKey.currentState?.showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context)!.configRecoveryHold),
          ));
        }
      }
      if (mounted) {
        mainScreenKey.currentState?.refresh();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final localizations = AppLocalizations.of(context)!;
    quickActions.setShortcutItems(<ShortcutItem>[
      ShortcutItem(
        type: 'start',
        localizedTitle: localizations.startAction,
        icon: 'play',
      ),
      ShortcutItem(
        type: 'stop',
        localizedTitle: localizations.stopAction,
        icon: 'stop',
      ),
      ShortcutItem(
        type: 'sos',
        localizedTitle: localizations.sosAction,
        icon: 'exclamation',
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
