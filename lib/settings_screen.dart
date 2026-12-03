import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:traccar_client/main.dart';
import 'package:traccar_client/password_service.dart';
import 'package:traccar_client/qr_code_screen.dart';

import 'admin_authorization.dart';
import 'owned_dialog.dart';
import 'grant_privacy_gate.dart';
import 'settings_locked_view.dart';
import 'config_journal_status.dart';
import 'client_policy.dart';
import 'enhanced_tracking_service.dart';
import 'configuration_service.dart';
import 'configuration_import_dialog.dart';
import 'tracking_presets.dart';
import 'l10n/app_localizations.dart';
import 'preferences.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.grant});
  final AdminGrant grant;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AdminGrant? _grant = widget.grant;
  bool _unlocking = false;
  final _protectedNavigator = GlobalKey<NavigatorState>();

  Future<void> _unlock() async {
    if (_unlocking) return;
    setState(() => _unlocking = true);
    AdminGrant? next;
    try {
      next = await PasswordService.authorize(context, AdminScope.settings);
      if (!mounted || next == null) return;
      PasswordService.revoke(_grant);
      setState(() => _grant = next);
      next = null;
    } finally {
      PasswordService.revoke(next);
      if (mounted) setState(() => _unlocking = false);
    }
  }

  @override
  void dispose() {
    PasswordService.revoke(_grant);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GrantPrivacyGate(
    changes: PasswordService.authorizationChanges,
    remaining: () => PasswordService.remaining(_grant, AdminScope.settings),
    locked: (_) => SettingsLockedView(onUnlock: _unlock, busy: _unlocking),
    // Isolate all settings dialogs and QR routes in this removable subtree.
    unlocked: (_) => NavigatorPopHandler<Object?>(
      onPopWithResult: (result) => _protectedNavigator.currentState?.pop(result),
      child: Navigator(
        key: _protectedNavigator,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          allowSnapshotting: false,
          builder: (_) => _SettingsContent(
            grant: _grant!,
            onExit: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    ),
  );
}

class _SettingsContent extends StatefulWidget {
  const _SettingsContent({required this.grant, required this.onExit});
  final AdminGrant grant;
  final VoidCallback onExit;

  @override
  State<_SettingsContent> createState() => _SettingsContentState();
}

class _SettingsContentState extends State<_SettingsContent> {
  bool advanced = false;
  AdminGrant get _grant => widget.grant;

  Future<bool> _ensureAuthorization() async =>
      mounted && PasswordService.valid(_grant, AdminScope.settings);

  Future<void> _applyLocalSetting(String key, Object value) async {
    if (!await _ensureAuthorization() || !mounted) return;
    try {
      await ConfigurationService.applyLocalSetting(key, value, grant: _grant);
    } catch (error) {
      if (mounted) {
        final s = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is ConfigurationPolicyDenied
            ? s.policyEditDenied : error is ConfigRecoveryHold
                ? s.configRecoveryHold : s.securityUnavailable),
        ));
      }
    }
  }


  String _getAccuracyLabel(String? key) {
    return switch (key) {
      'highest' => AppLocalizations.of(context)!.highestAccuracyLabel,
      'high' => AppLocalizations.of(context)!.highAccuracyLabel,
      'low' => AppLocalizations.of(context)!.lowAccuracyLabel,
      _ => AppLocalizations.of(context)!.mediumAccuracyLabel,
    };
  }

  Future<void> _editSetting(String title, String key, bool isInt) async {
    if (!await _ensureAuthorization() || !mounted) return;
    final initialValue = isInt
        ? Preferences.instance.getInt(key)?.toString() ?? '0'
        : Preferences.instance.getString(key) ?? '';

    var entered = initialValue;
    final errorMessage = AppLocalizations.of(context)!.invalidValue;

    final result = await showOwnedDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: TextFormField(
          initialValue: initialValue,
          onChanged: (value) => entered = value,
          keyboardType: isInt ? TextInputType.number : TextInputType.text,
          inputFormatters:
              isInt ? [FilteringTextInputFormatter.digitsOnly] : [],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.cancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, entered),
            child: Text(AppLocalizations.of(context)!.saveButton),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      if (key == Preferences.url) {
        final uri = Uri.tryParse(result);
        if (uri == null ||
            uri.host.isEmpty ||
            !(uri.scheme == 'http' || uri.scheme == 'https')) {
          messengerKey.currentState
              ?.showSnackBar(SnackBar(content: Text(errorMessage)));
          return;
        }
      }
      if (isInt) {
        int? intValue = int.tryParse(result);
        if (intValue != null) {
          if (key == Preferences.heartbeat &&
              intValue > 0 &&
              intValue < 60) {
            intValue = 60;
          }
          if (key == Preferences.syncBatchSize && intValue < 1) {
            intValue = 1;
          }
          if (key == Preferences.syncBatchInterval && intValue < 1) {
            intValue = 1;
          }
          await _applyLocalSetting(key, intValue);
        } else {
          return;
        }
      } else {
        await _applyLocalSetting(key, result);
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _changePassword() async {
    if (!await _ensureAuthorization() || !mounted) return;
    final grant = await PasswordService.authorize(context, AdminScope.password);
    if (grant == null || !mounted) {
      PasswordService.revoke(grant);
      return;
    }
    try {
      var entered = '';
      final result = await showOwnedDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          content: TextField(
            onChanged: (value) => entered = value,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.passwordLabel,
            ),
            obscureText: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context)!.cancelButton),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(AppLocalizations.of(context)!.saveButton),
            ),
          ],
        ),
      );
      if (result == true && mounted && PasswordService.valid(_grant, AdminScope.settings)) {
        try {
          await PasswordService.setPassword(entered, grant: grant);
        } catch (_) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.securityUnavailable)),
          );
        }
      }
    } finally {
      PasswordService.revoke(grant);
    }
  }

  Widget _buildListTile(String title, String key, bool isInt) {
    String? value;
    if (isInt) {
      final intValue = Preferences.instance.getInt(key);
      if (intValue != null &&
          (intValue > 0 ||
              key == Preferences.distance ||
              key == Preferences.heartbeatMaxAge)) {
        value = intValue.toString();
      } else {
        value = AppLocalizations.of(context)!.disabledValue;
      }
    } else {
      value = Preferences.instance.getString(key);
    }
    return ListTile(
      title: Text(title),
      subtitle: Text(value ?? ''),
      onTap: () => _editSetting(title, key, isInt),
    );
  }

  Widget _buildAccuracyListTile() {
    final accuracyOptions = ['highest', 'high', 'medium', 'low'];
    return ListTile(
      title: Text(AppLocalizations.of(context)!.accuracyLabel),
      subtitle: Text(
        _getAccuracyLabel(
          Preferences.instance.getString(Preferences.accuracy),
        ),
      ),
      onTap: () async {
        if (!await _ensureAuthorization() || !mounted) return;
        final selectedAccuracy = await showOwnedDialog<String>(
          context: context,
              builder: (context) => SimpleDialog(
            title: Text(AppLocalizations.of(context)!.accuracyLabel),
            children: accuracyOptions
                .map(
                  (option) => SimpleDialogOption(
                    child: Text(_getAccuracyLabel(option)),
                    onPressed: () => Navigator.pop(context, option),
                  ),
                )
                .toList(),
          ),
        );
        if (selectedAccuracy != null) {
          await _applyLocalSetting(
              Preferences.accuracy, selectedAccuracy);
          if (mounted) setState(() {});
        }
      },
    );
  }

  Widget _buildSyncModeTile() {
    final current =
        Preferences.instance.getString(Preferences.syncMode) ?? 'instant';
    return ListTile(
      title: const Text('Smart sync mode'),
      subtitle: Text(current.toUpperCase()),
      onTap: () async {
        if (!await _ensureAuthorization() || !mounted) return;
        final selected = await showOwnedDialog<String>(
          context: context,
              builder: (context) => SimpleDialog(
            title: const Text('Smart sync mode'),
            children: const [
              ('instant', 'Instant - upload as soon as possible'),
              ('batch', 'Batch - upload queued positions in bursts'),
              ('offline', 'Offline - keep queue until Sync now'),
            ]
                .map(
                  (option) => SimpleDialogOption(
                    child: Text(option.$2),
                    onPressed: () => Navigator.pop(context, option.$1),
                  ),
                )
                .toList(),
          ),
        );
        if (selected != null) {
          await _applyLocalSetting(
              Preferences.syncMode, selected);
          if (mounted) setState(() {});
        }
      },
    );
  }

  Future<void> _choosePreset() async {
    final strings = AppLocalizations.of(context)!;
    if (!await _ensureAuthorization() || !mounted) return;
    final selected = await showOwnedDialog<TrackingPreset>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(strings.presetTitle),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(strings.presetNotice)),
          for (final preset in TrackingPreset.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, preset),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(switch (preset) {
                  TrackingPreset.balanced => strings.presetBalanced,
                  TrackingPreset.vehicle => strings.presetVehicle,
                  TrackingPreset.motorcycle => strings.presetMotorcycle,
                  TrackingPreset.walking => strings.presetWalking,
                  TrackingPreset.stationary => strings.presetStationary,
                  TrackingPreset.batterySaver => strings.presetBatterySaver,
                }),
              ),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    await reviewTrackingPreset(context, selected);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isHighestAccuracy =
        Preferences.instance.getString(Preferences.accuracy) == 'highest';
    final distance = Preferences.instance.getInt(Preferences.distance);
    final syncMode =
        Preferences.instance.getString(Preferences.syncMode) ?? 'instant';
    final bufferEnabled =
        Preferences.instance.getBool(Preferences.buffer) ?? true;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onExit),
        title: Text(AppLocalizations.of(context)!.settingsTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () async {
              if (!await _ensureAuthorization() || !mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute(allowSnapshotting: false, builder: (_) => const QrCodeScreen()),
              );
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          if (Platform.isAndroid)
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(AppLocalizations.of(context)!.presetTitle),
              subtitle: Text(AppLocalizations.of(context)!.presetNotice),
              trailing: const Icon(Icons.chevron_right),
              onTap: _choosePreset,
            ),
          _buildListTile(
            AppLocalizations.of(context)!.idLabel,
            Preferences.id,
            false,
          ),
          _buildListTile(
            AppLocalizations.of(context)!.urlLabel,
            Preferences.url,
            false,
          ),
          _buildAccuracyListTile(),
          _buildListTile(
            AppLocalizations.of(context)!.distanceLabel,
            Preferences.distance,
            true,
          ),
          if (isHighestAccuracy || Platform.isAndroid && distance == 0)
            _buildListTile(
              AppLocalizations.of(context)!.intervalLabel,
              Preferences.interval,
              true,
            ),
          if (isHighestAccuracy)
            _buildListTile(
              AppLocalizations.of(context)!.angleLabel,
              Preferences.angle,
              true,
            ),
          _buildListTile(
            AppLocalizations.of(context)!.heartbeatLabel,
            Preferences.heartbeat,
            true,
          ),
          SwitchListTile(
            title: Text(AppLocalizations.of(context)!.advancedLabel),
            value: advanced,
            onChanged: (value) => setState(() => advanced = value),
          ),
          if (advanced)
            SwitchListTile(
              title: Text(AppLocalizations.of(context)!.bufferLabel),
              value: bufferEnabled,
              onChanged: (value) async {
                await _applyLocalSetting(
                    Preferences.buffer, value);
                if (mounted) setState(() {});
              },
            ),
          if (advanced && Platform.isAndroid)
            SwitchListTile(
              title: Text(AppLocalizations.of(context)!.wakelockLabel),
              value: Preferences.instance.getBool(Preferences.wakelock) ?? false,
              onChanged: (value) async {
                await _applyLocalSetting(
                    Preferences.wakelock, value);
                if (mounted) setState(() {});
              },
            ),
          if (advanced)
            SwitchListTile(
              title: Text(AppLocalizations.of(context)!.stopDetectionLabel),
              value:
                  Preferences.instance.getBool(Preferences.stopDetection) ?? true,
              onChanged: (value) async {
                await _applyLocalSetting(
                    Preferences.stopDetection, value);
                if (mounted) setState(() {});
              },
            ),
          if (advanced && Platform.isAndroid)
            SwitchListTile(
              title: Text(
                AppLocalizations.of(context)!.preferPlatformProvidersLabel,
              ),
              value: Preferences.instance
                      .getBool(Preferences.preferPlatformProviders) ??
                  false,
              onChanged: (value) async {
                await _applyLocalSetting(
                    Preferences.preferPlatformProviders, value);
                if (mounted) setState(() {});
              },
            ),
          if (advanced && Platform.isAndroid) const Divider(),
          if (advanced && Platform.isAndroid)
            SwitchListTile(
              title: const Text('Adaptive tracking profiles'),
              subtitle: const Text(
                'Automatically switch Driving, Walking, Stationary, Charging and Battery Saver profiles',
              ),
              value: Preferences.instance
                      .getBool(Preferences.adaptiveTracking) ??
                  true,
              onChanged: (value) async {
                await _applyLocalSetting(
                    Preferences.adaptiveTracking, value);
                if (mounted) setState(() {});
              },
            ),
          if (advanced && Platform.isAndroid)
            _buildListTile(
              'Heartbeat cached-position max age (seconds)',
              Preferences.heartbeatMaxAge,
              true,
            ),
          if (advanced && Platform.isAndroid) _buildSyncModeTile(),
          if (advanced && Platform.isAndroid && !bufferEnabled)
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Smart Sync requires position buffering'),
              subtitle: Text('Enable Buffer to use Batch or Offline mode.'),
            ),
          if (advanced && Platform.isAndroid && syncMode == 'batch') ...[
            _buildListTile(
              'Batch size',
              Preferences.syncBatchSize,
              true,
            ),
            _buildListTile(
              'Batch interval (seconds)',
              Preferences.syncBatchInterval,
              true,
            ),
          ],
          if (advanced && Platform.isAndroid)
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sync queued positions now'),
              subtitle: const Text(
                'Force a durable-queue drain, including Offline mode.',
              ),
              onTap: () async {
                if (!await _ensureAuthorization() || !mounted) return;
                await EnhancedTrackingService.syncNow();
                messengerKey.currentState?.showSnackBar(
                  const SnackBar(content: Text('Queue sync requested.')),
                );
              },
            ),
          if (advanced)
            ListTile(
              title: Text(AppLocalizations.of(context)!.passwordLabel),
              onTap: _changePassword,
            ),
        ],
      ),
    );
  }
}
