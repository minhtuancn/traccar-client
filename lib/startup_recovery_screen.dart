import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'geolocation_service.dart';
import 'l10n/app_localizations.dart';

/// Restricted startup UI; never constructs settings, enrollment or Start.
class StartupRecoveryScreen extends StatefulWidget {
  const StartupRecoveryScreen({super.key, this.stop = GeolocationService.stop});
  final Future<void> Function() stop;

  @override
  State<StartupRecoveryScreen> createState() => _StartupRecoveryScreenState();
}

class _StartupRecoveryScreenState extends State<StartupRecoveryScreen> {
  bool _busy = false;
  String? _outcome;

  Future<void> _stop() async {
    if (_busy) return;
    setState(() { _busy = true; _outcome = null; });
    String outcome = 'requested';
    try {
      await widget.stop();
    } on PlatformException catch (error) {
      outcome = error.code == 'tracking_stop_cleanup_incomplete'
          ? 'cleanup' : 'unknown';
    } catch (_) {
      outcome = 'unknown';
    }
    if (!mounted) return;
    setState(() { _busy = false; _outcome = outcome; });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final message = switch (_outcome) {
      'requested' => s.startupStopRequested,
      'cleanup' => s.trackingStopCleanupIncomplete,
      'unknown' => s.trackingStopUnconfirmed,
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('ZalGps')),
      body: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.shield_outlined, size: 48),
          const SizedBox(height: 16),
          Text(s.startupRecoveryTitle, style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Text(s.startupRecoveryNotice, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: _busy ? null : _stop,
            icon: const Icon(Icons.stop_circle_outlined), label: Text(s.stopAction)),
          if (_busy) const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()),
          if (message != null) Padding(
            padding: const EdgeInsets.all(12), child: Text(message, textAlign: TextAlign.center)),
        ]),
      )),
    );
  }
}
