import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';

/// Guidance only: no SDK calls, settings writes, permissions, network
/// requests, or enrollment. Explicit completion is an optional UI callback.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, required this.android, this.onComplete});
  final bool android;
  final Future<void> Function()? onComplete;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final topics = <(IconData, String, String)>[
      (Icons.qr_code, s.helpRegistrationTitle,
        widget.android ? s.helpRegistrationAndroid : s.helpRegistrationIos),
      (Icons.location_on_outlined, s.helpPermissionTitle,
        widget.android ? s.helpPermissionAndroid : s.helpPermissionIos),
      (Icons.tune, s.helpProfileTitle,
        widget.android ? s.helpProfileAndroid : s.helpProfileIos),
      (Icons.play_circle_outline, s.helpTrackingTitle, s.helpTrackingBody),
      (Icons.cloud_outlined, s.helpNetworkTitle, s.helpNetworkBody),
      (Icons.battery_charging_full, s.helpBatteryTitle,
        widget.android ? s.helpBatteryAndroid : s.helpBatteryIos),
      (Icons.shield_outlined, s.helpSecurityTitle, s.helpSecurityBody),
      (Icons.system_update, s.helpUpdateTitle,
        widget.android ? s.helpUpdateAndroid : s.helpUpdateIos),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.helpTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.helpWelcome, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(s.helpIntro),
          const SizedBox(height: 16),
          for (final (icon, title, body) in topics)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(child: ExpansionTile(
                leading: Icon(icon),
                title: Text(title),
                children: [Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Align(alignment: Alignment.centerLeft, child: Text(body)),
                )],
              )),
            ),
          if (widget.onComplete != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              child: FilledButton(
                onPressed: _saving ? null : () async {
                  setState(() => _saving = true);
                  try {
                    await widget.onComplete!();
                    if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
                      Navigator.pop(context);
                    }
                  } catch (_) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.helpSaveFailed)),
                    );
                  } finally {
                    if (mounted) setState(() => _saving = false);
                  }
                },
                child: Text(s.helpDone),
              ),
            ),
        ],
      ),
    );
  }
}
