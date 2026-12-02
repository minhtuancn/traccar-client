import 'package:flutter/material.dart';

import 'admin_authorization.dart';
import 'grant_privacy_gate.dart';
import 'password_service.dart';
import 'client_policy.dart';
import 'client_policy_service.dart';
import 'l10n/app_localizations.dart';

class ClientPolicyScreen extends StatefulWidget {
  const ClientPolicyScreen({super.key, this.read = ClientPolicyService.read});
  final Future<ClientPolicy> Function() read;

  @override
  State<ClientPolicyScreen> createState() => _ClientPolicyScreenState();
}

class _ClientPolicyScreenState extends State<ClientPolicyScreen> {
  late Future<ClientPolicy> _observation = _readPolicy();
  AdminGrant? _detailsGrant;
  bool _authorizing = false;

  Future<ClientPolicy> _readPolicy() async {
    try {
      return await widget.read().timeout(const Duration(seconds: 5));
    } catch (_) {
      return ClientPolicy.unavailable();
    }
  }

  void _refreshPolicy() {
    final observation = _readPolicy();
    setState(() {
      _observation = observation;
    });
  }

  Future<void> _authorizeDetails() async {
    if (_authorizing) return;
    setState(() => _authorizing = true);
    AdminGrant? next;
    try {
      next = await PasswordService.authorize(context, AdminScope.policy);
      if (!mounted || next == null) return;
      PasswordService.revoke(_detailsGrant);
      final observation = _readPolicy();
      setState(() {
        _detailsGrant = next;
        _observation = observation;
      });
      next = null;
    } finally {
      PasswordService.revoke(next);
      if (mounted) setState(() => _authorizing = false);
    }
  }

  void _lockDetails() {
    PasswordService.revoke(_detailsGrant);
    setState(() => _detailsGrant = null);
  }

  @override
  void dispose() {
    PasswordService.revoke(_detailsGrant);
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    String flag(bool? value) => value == null ? s.dashboardUnknown :
        value ? s.dashboardOn : s.dashboardOff;
    return Scaffold(
      appBar: AppBar(title: Text(s.policyTitle), actions: [
        IconButton(tooltip: s.dashboardRefresh, icon: const Icon(Icons.refresh),
          onPressed: _refreshPolicy),
      ]),
      body: FutureBuilder<ClientPolicy>(
        future: _observation,
        builder: (context, snapshot) {
          // Do not show a previous unlocked observation during refresh.
          final policy = snapshot.connectionState == ConnectionState.done && !snapshot.hasError
              ? snapshot.data ?? ClientPolicy.unavailable()
              : ClientPolicy.unavailable();
          final observed = policy.availability == PolicyAvailability.observed;
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator(),
            Text(s.policyNotice),
            const SizedBox(height: 12),
            Card(child: Column(children: [
              ListTile(title: Text(s.policyObservation),
                subtitle: Text(switch (policy.availability) {
                  PolicyAvailability.observed => s.policyObserved,
                  PolicyAvailability.unavailable => s.policyUnavailable,
                  PolicyAvailability.unsupported => s.policyUnsupported,
                })),
              ListTile(title: Text(s.policyDeviceOwner),
                trailing: Text(flag(policy.deviceOwner))),
              ListTile(title: Text(s.policyProfileOwner),
                trailing: Text(flag(policy.profileOwner))),
            ])),
            const SizedBox(height: 16),
            if (observed) ...[
              if (policy.lockedFields.isEmpty) Text(s.policyNoLocks)
              else Card(child: ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(s.policyLockedFields),
                trailing: Text(policy.lockedFields.length.toString()),
              )),
              GrantPrivacyGate(
                changes: PasswordService.authorizationChanges,
                remaining: () => PasswordService.remaining(_detailsGrant, AdminScope.policy),
                locked: (_) => ListTile(
                  leading: const Icon(Icons.admin_panel_settings_outlined),
                  title: Text(s.policyDetails),
                  subtitle: Text(s.policyDetailsNotice),
                  trailing: const Icon(Icons.lock_outline),
                  enabled: !_authorizing,
                  onTap: _authorizing ? null : _authorizeDetails,
                ),
                unlocked: (_) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextButton.icon(
                      onPressed: _lockDetails,
                      icon: const Icon(Icons.lock_outline),
                      label: Text(s.policyLockDetails),
                    ),
                    for (final field in policy.lockedFields.toList()..sort())
                      ListTile(leading: const Icon(Icons.lock_outline),
                        title: Text(policyFieldLabel(s, field))),
                  ],
                ),
              ),
            ],
          ]);
        },
      ),
    );
  }
}

/// Label only allowlisted fields; never display an unrecognized raw key.
String policyFieldLabel(AppLocalizations s, String field) => switch (field) {
  'id' => s.idLabel,
  'url' => s.urlLabel,
  'accuracy' => s.accuracyLabel,
  'interval' => s.intervalLabel,
  'distance' => s.distanceLabel,
  'angle' => s.angleLabel,
  'heartbeat' => s.heartbeatLabel,
  'buffer' => s.bufferLabel,
  'wakelock' => s.wakelockLabel,
  'stop_detection' => s.stopDetectionLabel,
  'prefer_platform_providers' => s.preferPlatformProvidersLabel,
  'adaptive_tracking' => s.policyAdaptive,
  'sync_mode' => s.policySyncMode,
  'sync_batch_size' => s.policyBatchSize,
  'sync_batch_interval' => s.policyBatchInterval,
  'heartbeat_max_age' => s.policyHeartbeatAge,
  _ => s.dashboardUnknown,
};
