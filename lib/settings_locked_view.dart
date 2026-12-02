import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';

/// Intentionally contains no settings values, QR tools or advanced controls.
class SettingsLockedView extends StatelessWidget {
  const SettingsLockedView({super.key, required this.onUnlock, required this.busy});
  final VoidCallback onUnlock;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.settingsTitle)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                      child: const Icon(Icons.lock_outline, size: 32),
                    ),
                    const SizedBox(height: 20),
                    Text(s.settingsLockedTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 12),
                    Text(s.settingsLockedNotice, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: busy ? null : onUnlock,
                        icon: const Icon(Icons.lock_open),
                        label: Text(s.settingsUnlock),
                      ),
                    ),
                    if (busy) const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: LinearProgressIndicator(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
