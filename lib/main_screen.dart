import 'dart:io';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:traccar_client/main.dart';
import 'package:traccar_client/password_service.dart';
import 'package:traccar_client/preferences.dart';

import 'admin_authorization.dart';
import 'config_journal_status.dart';
import 'activation_code.dart';
import 'device_dashboard_screen.dart';
import 'help_screen.dart';
import 'qr_code_screen.dart';
import 'geolocation_service.dart';
import 'l10n/app_localizations.dart';
import 'settings_screen.dart';
import 'provisioning_service.dart';
import 'status_screen.dart';
import 'update_service.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, required this.themeMode, required this.onThemeChanged});
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<MainScreen> createState() => MainScreenState();
}

class MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  bool trackingEnabled = false;
  bool _trackingObserved = false;
  int _trackingReadGeneration = 0;
  bool enrolling = false;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshState();
    }
  }

  Future<void> _refreshState() async {
    final generation = ++_trackingReadGeneration;
    try {
      final tracking = await GeolocationService.tracker.isTracking();
      if (!mounted || generation != _trackingReadGeneration) return;
      setState(() {
        trackingEnabled = tracking;
        _trackingObserved = true;
      });
    } catch (_) {
      if (mounted && generation == _trackingReadGeneration) {
        setState(() => _trackingObserved = false);
      }
    }
  }

  void refresh() {
    if (mounted) _refreshState();
  }

  Future<void> _enrollDevice({bool linkExisting = false}) async {
    if (enrolling || trackingEnabled || (!linkExisting && !Preferences.canEnroll)) return;
    final expectedStopEpoch = GeolocationService.stopEpoch;
    final localizations = AppLocalizations.of(context)!;
    var enteredCode = "";
    var fieldGeneration = 0;
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: Text(linkExisting ? localizations.enrollLinkExisting : localizations.enrollTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(linkExisting ? localizations.enrollLinkDescription : localizations.enrollNewDescription),
                TextFormField(
                  key: ValueKey(fieldGeneration),
                  initialValue: enteredCode,
                  onChanged: (value) {
                    enteredCode = value;
                    updateDialog(() {});
                  },
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: localizations.activationCodeLabel),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(localizations.enrollScanCode),
                  onPressed: () async {
                    final scanned = await Navigator.push<String>(
                      dialogContext,
                      MaterialPageRoute(builder: (_) => const QrCodeScreen(activationOnly: true)),
                    );
                    if (!dialogContext.mounted || ActivationCode.parse(scanned) == null) return;
                    updateDialog(() {
                      enteredCode = scanned!;
                      fieldGeneration++;
                    });
                  },
                ),
                Text(localizations.enrollQrReview),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(localizations.cancelButton),
            ),
            FilledButton(
              onPressed: ActivationCode.parse(enteredCode.trim()) == null
                  ? null : () => Navigator.pop(dialogContext, enteredCode.trim()),
              child: Text(localizations.enrollButton),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ActivationCode.parse(code) == null) return;
    if (expectedStopEpoch != GeolocationService.stopEpoch || enrolling) return;
    setState(() => enrolling = true);
    AdminGrant? grant;
    try {
      grant = await PasswordService.authorize(context, AdminScope.enrollment);
      if (!mounted || grant == null || expectedStopEpoch != GeolocationService.stopEpoch) return;
      await ProvisioningService.enroll(code!, linkExisting: linkExisting, grant: grant,
          expectedStopEpoch: expectedStopEpoch);
      messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(localizations.enrollSuccess)),
      );
    } catch (error) {
      messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(error is ConfigRecoveryHold
            ? localizations.configRecoveryHold : localizations.enrollError)),
      );
    } finally {
      PasswordService.revoke(grant);
      if (mounted) setState(() => enrolling = false);
    }
  }

  Widget _buildEnrollmentCard() {
    final strings = AppLocalizations.of(context)!;
    final registeredName = Preferences.instance.getString(Preferences.provisionedName);
    final deviceId = Preferences.instance.getString(Preferences.id) ?? '';
    final canLink = Preferences.instance.getString(Preferences.url) == ProvisioningService.gpsUrl;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.enrollTitle, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(registeredName != null
                ? strings.enrollConfirmed
                : (Preferences.canEnroll ? strings.enrollPendingLabel : strings.enrollManualLabel)),
            if (registeredName != null) Text(registeredName),
            SelectableText(deviceId),
            if (trackingEnabled && registeredName == null)
              Text(strings.enrollStopTracking),
            if (!canLink && registeredName == null)
              Text(strings.enrollServerMismatch),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (registeredName == null)
                  FilledButton.tonal(
                    onPressed: enrolling || trackingEnabled || !canLink
                        ? null : () => _enrollDevice(linkExisting: true),
                    child: Text(strings.enrollLinkExisting),
                  ),
                if (registeredName == null && Preferences.canEnroll)
                  FilledButton.tonal(
                    onPressed: enrolling || trackingEnabled
                        ? null : () => _enrollDevice(),
                    child: Text(enrolling ? strings.enrollingLabel : strings.enrollButton),
                  ),
                TextButton.icon(
                  onPressed: () => Clipboard.setData(ClipboardData(text: deviceId)),
                  icon: const Icon(Icons.copy),
                  label: Text(strings.enrollCopyId),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrackingCard() {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Icon(Icons.location_on_outlined,
                    size: 28, color: colors.onPrimaryContainer),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(strings.trackingTitle, style: theme.textTheme.titleLarge),
                  Text(_trackingObserved
                    ? (trackingEnabled ? strings.dashboardOn : strings.dashboardOff)
                    : strings.dashboardUnknown,
                    style: theme.textTheme.titleMedium),
                  Text(strings.trackingStateHint, style: theme.textTheme.bodySmall),
                ],
              )),
            ]),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context)!.idLabel),
              subtitle: Text(Preferences.instance.getString(Preferences.id) ?? ''),
            ),
            if (Platform.isAndroid) ...[
              Text(
                AppLocalizations.of(context)!.disclosureMessage,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context)!.trackingLabel),
              value: trackingEnabled,
              onChanged: (bool value) async {
                if (!value) {
                  FirebaseCrashlytics.instance.log('tracking_toggle_stop');
                  try {
                    await GeolocationService.stop();
                  } on PlatformException catch (error) {
                    if (mounted) {
                      final strings = AppLocalizations.of(context)!;
                      messengerKey.currentState?.showSnackBar(SnackBar(
                        content: Text(error.code == 'tracking_stop_cleanup_incomplete'
                            ? strings.trackingStopCleanupIncomplete
                            : strings.trackingStopUnconfirmed),
                      ));
                    }
                  } finally {
                    await _refreshState();
                  }
                  return;
                }
                if (enrolling || !_trackingObserved) return;
                final expectedStopEpoch = GeolocationService.stopEpoch;
                final grant = await PasswordService.authorize(context, AdminScope.start);
                if (!mounted || grant == null || enrolling) {
                  PasswordService.revoke(grant);
                  return;
                }
                try {
                  FirebaseCrashlytics.instance.log('tracking_toggle_start');
                  await GeolocationService.start(grant: grant, expectedStopEpoch: expectedStopEpoch);
                } on PlatformException catch (error) {
                  if (!mounted) return;
                  final strings = AppLocalizations.of(context)!;
                  messengerKey.currentState?.showSnackBar(SnackBar(
                    content: Text(error.code == 'tracking_authorization_expired'
                        ? strings.securityUnavailable
                        : error.code == 'configuration_recovery_hold'
                            ? strings.configRecoveryHold
                            : strings.trackingTransitionBusy),
                    duration: const Duration(seconds: 4),
                  ));
                } finally {
                  PasswordService.revoke(grant);
                  await _refreshState();
                }
              },
            ),
            if (!_trackingObserved)
              TextButton.icon(
                onPressed: () async {
                  try {
                    await GeolocationService.stop();
                  } on PlatformException catch (error) {
                    if (mounted) {
                      final strings = AppLocalizations.of(context)!;
                      messengerKey.currentState?.showSnackBar(SnackBar(
                        content: Text(error.code == 'tracking_stop_cleanup_incomplete'
                            ? strings.trackingStopCleanupIncomplete
                            : strings.trackingStopUnconfirmed),
                      ));
                    }
                  } finally {
                    await _refreshState();
                  }
                },
                icon: const Icon(Icons.stop_circle_outlined),
                label: Text(strings.stopAction),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: enrolling ? null : () async {
                    try {
                      await GeolocationService.requestPosition();
                    } on PlatformException {
                      // permission denied or location error
                    }
                  },
                  child: Text(AppLocalizations.of(context)!.locationButton),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.errorContainer,
                    foregroundColor: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                  onPressed: enrolling ? null : () async {
                    try {
                      await GeolocationService.requestPosition(alarm: 'sos');
                    } on PlatformException {
                      // permission denied or location error
                    }
                  },
                  child: Text(AppLocalizations.of(context)!.sosAction),
                ),
                FilledButton.tonal(
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const StatusScreen()));
                  },
                  child: Text(AppLocalizations.of(context)!.statusButton),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkUpdate() async {
    if (_checkingUpdate) return;
    final strings = AppLocalizations.of(context)!;
    setState(() => _checkingUpdate = true);
    try {
      final build = await UpdateService.currentBuild();
      final manifest = await UpdateService.check(build);
      if (!mounted) return;
      final download = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.updateCheck),
          content: Text(manifest == null
              ? strings.updateNone
              : '${strings.updateAvailable}: ${manifest.version} (+${manifest.build})\n\n${strings.updateManualNotice}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('OK')),
            if (manifest != null)
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.updateDownload)),
          ],
        ),
      );
      if (!mounted || download != true || manifest == null) return;
      await UpdateService.prepare(manifest);
      if (!mounted) {
        await UpdateService.discard();
        return;
      }
      final install = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.updateVerified),
          content: Text(strings.updateConfirmInstall),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.cancelButton)),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.updateInstall)),
          ],
        ),
      );
      if (mounted && install == true) {
        // Allow dialog dismissal to settle before launching the OS installer.
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) await UpdateService.installPrepared();
      } else {
        await UpdateService.discard();
      }
    } on PlatformException catch (error) {
      if (mounted) messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(error.code == 'install_permission'
            ? strings.updatePermission : strings.updateFailed)),
      );
    } catch (_) {
      if (mounted) messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(strings.updateFailed)),
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Widget _buildSettingsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context)!.settingsTitle),
              titleTextStyle: Theme.of(context).textTheme.headlineMedium,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.lock_outline),
              title: Text(AppLocalizations.of(context)!.settingsAdminTitle),
              subtitle: Text(AppLocalizations.of(context)!.settingsAdminNotice),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: enrolling ? null : () async {
                    final grant = await PasswordService.authorize(context, AdminScope.settings);
                    if (grant == null || !mounted) {
                      PasswordService.revoke(grant);
                      return;
                    }
                    try {
                      await Navigator.push(context, MaterialPageRoute(
                        allowSnapshotting: false,
                        builder: (_) => SettingsScreen(grant: grant)));
                    } finally {
                      PasswordService.revoke(grant);
                    }
                    if (mounted) setState(() {});
                  },
                  child: Text(AppLocalizations.of(context)!.settingsButton),
                ),
                if (Platform.isAndroid)
                  TextButton.icon(
                    onPressed: _checkingUpdate ? null : _checkUpdate,
                    icon: const Icon(Icons.system_update),
                    label: Text(_checkingUpdate
                        ? AppLocalizations.of(context)!.updateChecking
                        : AppLocalizations.of(context)!.updateCheck),
                  ),
              ],
            ),
          ]
        ),
      ),
    );
  }

  Future<void> _openHelp() async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => HelpScreen(
        android: Platform.isAndroid,
        onComplete: Preferences.instance.getBool(Preferences.guideRead) == true
          ? null : () => Preferences.instance.setBool(Preferences.guideRead, true),
      ),
    ));
    if (mounted) setState(() {});
  }

  Widget _buildGuideCard() {
    final s = AppLocalizations.of(context)!;
    return Card(child: ListTile(
      leading: const Icon(Icons.menu_book_outlined),
      title: Text(s.helpWelcome),
      subtitle: Text(s.helpIntro),
      trailing: const Icon(Icons.chevron_right),
      onTap: _openHelp,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ZalGps'),
        actions: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.helpTitle,
            icon: const Icon(Icons.help_outline),
            onPressed: _openHelp,
          ),
          PopupMenuButton<ThemeMode>(
            tooltip: AppLocalizations.of(context)!.appearanceTitle,
            icon: const Icon(Icons.brightness_6_outlined),
            initialValue: widget.themeMode,
            onSelected: widget.onThemeChanged,
            itemBuilder: (context) {
              final s = AppLocalizations.of(context)!;
              return [
                PopupMenuItem(value: ThemeMode.system, child: Text(s.appearanceSystem)),
                PopupMenuItem(value: ThemeMode.light, child: Text(s.appearanceLight)),
                PopupMenuItem(value: ThemeMode.dark, child: Text(s.appearanceDark)),
              ];
            },
          ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.dashboardTitle,
            icon: const Icon(Icons.monitor_heart_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const DeviceDashboardScreen())),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
          children: [
            if (Platform.isAndroid) ...[
              _buildEnrollmentCard(),
              const SizedBox(height: 16),
            ],
            _buildTrackingCard(),
            const SizedBox(height: 16),
            if (Preferences.instance.getBool(Preferences.guideRead) != true) ...[
              _buildGuideCard(),
              const SizedBox(height: 16),
            ],
            _buildSettingsCard(),
          ],
        ),
        )),
      ),
    );
  }
}
