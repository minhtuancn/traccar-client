import 'package:flutter/material.dart';

import 'admin_authorization.dart';
import 'owned_dialog.dart';
import 'grant_privacy_gate.dart';
import 'config_journal_status.dart';
import 'client_policy.dart';
import 'configuration_service.dart';
import 'configuration_import.dart';
import 'tracking_presets.dart';
import 'l10n/app_localizations.dart';
import 'password_service.dart';

/// Shared QR/deep link review. Show only allowlisted tracking values; never
/// display raw QR data, credentials or a supplied device identifier.
Future<bool> reviewConfigurationImport(BuildContext context, Uri uri) async {
  return _reviewAndApply(context, () => ConfigurationService.reviewUri(uri));
}

Future<bool> reviewTrackingPreset(BuildContext context, TrackingPreset preset) =>
    _reviewAndApply(context, () => ConfigurationService.reviewPreset(preset));

Future<bool> _reviewAndApply(BuildContext context,
    ConfigurationImportReview Function() createReview) async {
  final strings = AppLocalizations.of(context)!;
  AdminGrant? grant;
  try {
    grant = await PasswordService.authorize(context, AdminScope.import);
    if (grant == null || !context.mounted) {
      return false;
    }
    final review = createReview();
    final confirmed = await showOwnedDialog<bool>(
      context: context,
      builder: (dialogContext) => GrantPrivacyGate(
        changes: PasswordService.authorizationChanges,
        remaining: () => PasswordService.remaining(grant, AdminScope.import),
        locked: (_) => AlertDialog(
          title: Text(strings.settingsLockedTitle),
          content: Text(strings.settingsLockedNotice),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(strings.cancelButton)),
          ],
        ),
        unlocked: (_) => AlertDialog(
        scrollable: true,
        title: Text(strings.configurationMessage),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.importReviewNotice),
            const SizedBox(height: 12),
            for (final entry in review.settings.entries)
              Text('${_fieldLabel(strings, entry.key)}: ${review.baseline[entry.key] ?? "—"} → ${entry.value}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.cancelButton)),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.okButton)),
        ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) {
      return false;
    }
    await ConfigurationService.applyReviewedImport(review, grant: grant);
    return true;
  } catch (error) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error is ConfigurationPolicyDenied
        ? strings.policyEditDenied : error is ConfigRecoveryHold
            ? strings.configRecoveryHold : strings.importRejected)),
    );
    return false;
  } finally {
    PasswordService.revoke(grant);
  }
}

String _fieldLabel(AppLocalizations s, String key) => switch (key) {
  'interval' => s.intervalLabel,
  'distance' => s.distanceLabel,
  'heartbeat' => s.heartbeatLabel,
  'accuracy' => s.accuracyLabel,
  'sync_mode' => s.presetSyncMode,
  _ => key,
};
