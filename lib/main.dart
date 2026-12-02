import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_links/app_links.dart';
import 'package:rate_my_app/rate_my_app.dart';
import 'package:traccar_client/password_service.dart';
import 'package:traccar_client/push_service.dart';
import 'package:traccar_client/quick_actions.dart';

import 'configuration_import_dialog.dart';
import 'config_journal_status.dart';
import 'startup_configuration_gate.dart';
import 'startup_recovery_screen.dart';
import 'admin_authorization.dart';
import 'geolocation_service.dart';
import 'l10n/app_localizations.dart';
import 'main_screen.dart';
import 'managed_config_service.dart';
import 'preferences.dart';
import 'zalgps_theme.dart';

final messengerKey = GlobalKey<ScaffoldMessengerState>();
final navigatorKey = GlobalKey<NavigatorState>();
final mainScreenKey = GlobalKey<MainScreenState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StartupGate());
}

class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  late final Future<void> _startup = _initialize();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done && !snapshot.hasError) {
          return const MainApp();
        }
        return MaterialApp(
          title: 'ZalGps',
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: snapshot.error is ConfigRecoveryHold
              ? const StartupRecoveryScreen()
              : Scaffold(
            appBar: AppBar(title: const Text('ZalGps')),
            body: Builder(builder: (context) {
              final strings = AppLocalizations.of(context)!;
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!snapshot.hasError) const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(snapshot.hasError ? strings.startupFailed : strings.startupLoading),
                  ],
                ),
              ));
            }),
          ),
        );
      },
    );
  }
}

Future<void> _initialize() async {
  await Firebase.initializeApp();
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  await initializeStartupConfiguration(
    initializePreferences: Preferences.init,
    initializeSdk: () => GeolocationService.init(Preferences.buildConfig()),
  );
  try {
    await PasswordService.migrate();
  } catch (_) {
    // Keep the UI (including Stop) available. Protected operations fail
    // closed if the secure credential cannot be read or migrated.
    debugPrint('ZalGps local credential migration unavailable');
  }
  await ManagedConfigService.init();
  unawaited(PushService.init().catchError((Object error, StackTrace stack) {
    debugPrint('ZalGps notification initialization failed');
  }));
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  late ThemeMode _themeMode = ZalGpsTheme.parse(Preferences.instance.get(Preferences.appearance));
  bool _savingAppearance = false;
  RateMyApp rateMyApp = RateMyApp(minDays: 7, minLaunches: 10);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) PasswordService.updateLifecycle(state);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _initLinks();
      await rateMyApp.init();
      final dialogContext = navigatorKey.currentContext;
      if (dialogContext != null && dialogContext.mounted && rateMyApp.shouldOpenDialog) {
        await rateMyApp.showRateDialog(dialogContext);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    PasswordService.updateLifecycle(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PasswordService.updateLifecycle(AppLifecycleState.detached);
    super.dispose();
  }

  Future<void> _initLinks() async {
    AppLinks().uriLinkStream.listen(_handleUri);
  }

  Future<void> _handleUri(Uri uri) async {
    if (uri.scheme != 'org.traccar.client') return;
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    if (uri.host == 'action') {
      if (uri.pathSegments.length != 1 || uri.hasQuery || uri.hasFragment) return;
      final action = uri.pathSegments.single;
      if (action != 'start' && action != 'stop') return;
      final expectedStopEpoch = GeolocationService.stopEpoch;
      final strings = AppLocalizations.of(context)!;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: Text(action == 'start' ? strings.startAction : strings.stopAction),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.cancelButton)),
            TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.okButton)),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      AdminGrant? grant;
      try {
        if (action == 'start') {
          if (expectedStopEpoch != GeolocationService.stopEpoch) return;
          grant = await PasswordService.authorize(context, AdminScope.start);
          if (!context.mounted || grant == null) return;
          await GeolocationService.start(grant: grant, expectedStopEpoch: expectedStopEpoch);
        } else {
          await GeolocationService.stop();
        }
      } on PlatformException catch (error) {
        if (context.mounted) {
          final message = switch (error.code) {
            'configuration_recovery_hold' => strings.configRecoveryHold,
            'tracking_stop_cleanup_incomplete' => strings.trackingStopCleanupIncomplete,
            'tracking_stop_unconfirmed' => strings.trackingStopUnconfirmed,
            _ => null,
          };
          if (message != null) {
            messengerKey.currentState?.showSnackBar(SnackBar(content: Text(message)));
          }
        }
      } finally {
        PasswordService.revoke(grant);
      }
      mainScreenKey.currentState?.refresh();
      return;
    }
    if (await reviewConfigurationImport(context, uri)) {
      mainScreenKey.currentState?.refresh();
    }
  }

  Future<void> _changeAppearance(ThemeMode mode) async {
    if (_savingAppearance || mode == _themeMode) return;
    _savingAppearance = true;
    try {
      await Preferences.instance.setString(Preferences.appearance, mode.name);
      if (mounted) setState(() => _themeMode = mode);
    } catch (_) {
      final context = navigatorKey.currentContext;
      if (context != null && context.mounted) {
        messengerKey.currentState?.showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context)!.appearanceSaveFailed),
        ));
      }
    } finally {
      _savingAppearance = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ZalGps',
      scaffoldMessengerKey: messengerKey,
      navigatorKey: navigatorKey,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ZalGpsTheme.build(Brightness.light),
      darkTheme: ZalGpsTheme.build(Brightness.dark),
      themeMode: _themeMode,
      home: Stack(
        children: [
          const QuickActionsInitializer(),
          MainScreen(key: mainScreenKey, themeMode: _themeMode, onThemeChanged: _changeAppearance),
        ],
      ),
    );
  }
}
