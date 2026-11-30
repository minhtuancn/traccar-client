import 'package:flutter/material.dart';

import 'admin_authorization.dart';
import 'configuration_service.dart';
import 'l10n/app_localizations.dart';
import 'password_service.dart';

/// Shared QR/deep link review. Show only allowlisted tracking values; never
/// display raw QR data, credentials or a supplied device identifier.
Future<bool> reviewConfigurationImport(BuildContext context, Uri uri) async {
  final strings = AppLocalizations.of(context)!;
  try {
    final review = ConfigurationService.reviewUri(uri);
    final grant = await PasswordService.authorize(context, AdminScope.import);
    if (grant == null || !context.mounted) {
      return false;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.configurationMessage),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.importReviewNotice),
            const SizedBox(height: 12),
            for (final entry in review.settings.entries)
              Text('${entry.key}: ${review.baseline[entry.key] ?? "—"} → ${entry.value}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.cancelButton)),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.okButton)),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      PasswordService.revoke(grant);
      return false;
    }
    try {
      await ConfigurationService.applyReviewedImport(review, grant: grant);
    } finally {
      PasswordService.revoke(grant);
    }
    return true;
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.importRejected)),
    );
    return false;
  }
}
