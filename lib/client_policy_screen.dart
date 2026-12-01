import 'package:flutter/material.dart';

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
  late Future<ClientPolicy> _observation = widget.read();

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    String flag(bool? value) => value == null ? s.dashboardUnknown :
        value ? s.dashboardOn : s.dashboardOff;
    return Scaffold(
      appBar: AppBar(title: Text(s.policyTitle), actions: [
        IconButton(tooltip: s.dashboardRefresh, icon: const Icon(Icons.refresh),
          onPressed: () => setState(() => _observation = widget.read())),
      ]),
      body: FutureBuilder<ClientPolicy>(
        future: _observation,
        builder: (context, snapshot) {
          // Do not show a previous unlocked observation during refresh.
          final policy = snapshot.connectionState == ConnectionState.done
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
              Text(s.policyLockedFields, style: Theme.of(context).textTheme.titleMedium),
              if (policy.lockedFields.isEmpty) Text(s.policyNoLocks),
              for (final field in policy.lockedFields.toList()..sort())
                ListTile(leading: const Icon(Icons.lock_outline),
                  title: Text(field)),
            ],
          ]);
        },
      ),
    );
  }
}
