import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'device_diagnostics.dart';
import 'diagnostic_advice.dart';
import 'client_policy_screen.dart';
import 'l10n/app_localizations.dart';
import 'status_refresh_gate.dart';

class DeviceDashboardScreen extends StatefulWidget {
  const DeviceDashboardScreen({super.key, this.port});
  final TrackingDiagnosticsPort? port;

  @override
  State<DeviceDashboardScreen> createState() => _DeviceDashboardScreenState();
}

class _DeviceDashboardScreenState extends State<DeviceDashboardScreen> {
  late final TrackingDiagnosticsPort _port = widget.port ?? SdkTrackingDiagnostics();
  final _gate = StatusRefreshGate();
  DeviceDiagnostics _snapshot = const DeviceDiagnostics();
  DateTime? _observedAt;
  Timer? _slow;
  bool _delayed = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _slow?.cancel();
    _gate.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _gate.isBusy) return;
    try {
      await _gate.run(() async {
        setState(() {
          _delayed = false;
          _observedAt = null;
          _snapshot = const DeviceDiagnostics();
        });
        _slow = Timer(const Duration(seconds: 10), () {
          if (mounted) setState(() => _delayed = true);
        });
        final value = await _port.read();
        if (!mounted) return;
        setState(() {
          _snapshot = value;
          _observedAt = DateTime.now();
          _delayed = false;
        });
      });
    } catch (_) {
      if (mounted) setState(() => _delayed = true);
    } finally {
      _slow?.cancel();
      if (mounted) setState(() {});
    }
  }

  Widget _buildAdvice(BuildContext context, DeviceDiagnostics d) {
    final s = AppLocalizations.of(context)!;
    final findings = diagnosticAdvice(d);
    String message(DiagnosticAdvice advice) => switch (advice) {
      DiagnosticAdvice.locationDisabled => s.adviceLocationDisabled,
      DiagnosticAdvice.locationPermissionMissing => s.adviceLocationPermission,
      DiagnosticAdvice.backgroundPermissionMissing => s.adviceBackgroundPermission,
      DiagnosticAdvice.networkNotValidated => s.adviceNetwork,
      DiagnosticAdvice.insecureTransport => s.adviceTransport,
      DiagnosticAdvice.lowBattery => s.adviceLowBattery,
      DiagnosticAdvice.powerSaving => s.advicePowerSaving,
      DiagnosticAdvice.observationsIncomplete => s.adviceIncomplete,
    };
    return Card(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.adviceTitle, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (findings.isEmpty) Text(s.adviceNoFinding),
        for (final advice in findings)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(advice == DiagnosticAdvice.observationsIncomplete
                ? Icons.info_outline : Icons.tips_and_updates_outlined, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(message(advice))),
            ]),
          ),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final d = _snapshot;
    final observed = _observedAt;
    final sync = d.enhanced;
    String flag(bool? value, String yes, String no) =>
        value == null ? s.dashboardUnknown : value ? yes : no;
    Widget item(IconData icon, String name, String value, {String? detail}) =>
        ListTile(leading: Icon(icon), title: Text(name), subtitle: detail == null
            ? null : Text(detail), trailing: Text(value, textAlign: TextAlign.end));
    return Scaffold(
      appBar: AppBar(title: Text(s.dashboardTitle), actions: [
        IconButton(tooltip: s.dashboardRefresh, onPressed: _gate.isBusy ? null : _refresh,
            icon: const Icon(Icons.refresh)),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        if (_gate.isBusy) const LinearProgressIndicator(),
        if (_delayed) Text(s.statusRefreshStale),
        Text(observed == null ? s.dashboardUnknown
            : '${s.dashboardObserved}: ${DateFormat('HH:mm:ss').format(observed)}'),
        Card(child: Column(children: [
          item(Icons.route, s.trackingLabel, flag(d.tracking, s.dashboardOn, s.dashboardOff)),
          item(Icons.cloud, s.dashboardServerSecurity,
              flag(d.secureServer, 'HTTPS', 'HTTP'), detail: s.dashboardNotReachability),
          item(Icons.wifi, s.dashboardNetwork, flag(d.validatedNetwork, s.dashboardOn, s.dashboardOff),
              detail: s.dashboardNetworkHint),
          item(Icons.pending_actions, s.statusQueuedPositions,
              sync?.pendingPositionCount.toString() ?? s.dashboardUnknown),
          item(Icons.sync, s.statusLastSync, sync == null ? s.dashboardUnknown
              : sync.lastSuccessfulSyncMillis == null ? s.statusNever
              : DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(sync.lastSuccessfulSyncMillis!))),
        ])),
        Card(child: Column(children: [
          item(Icons.location_on, s.dashboardLocationService,
              flag(d.locationEnabled, s.dashboardOn, s.dashboardOff)),
          item(Icons.gps_fixed, s.dashboardLocationPermission,
              flag(d.locationPermission, s.dashboardGranted, s.dashboardNotGranted)),
          item(Icons.location_searching,
              Platform.isIOS ? s.dashboardAlwaysAuthorization : s.dashboardBackgroundPermission,
              flag(d.backgroundPermission, s.dashboardGranted, s.dashboardNotGranted),
              detail: Platform.isIOS ? s.dashboardAlwaysHint : null),
          item(Icons.battery_std, s.dashboardBattery, d.batteryPercent == null
              ? s.dashboardUnknown : '${d.batteryPercent}%'),
          item(Icons.battery_saver, s.dashboardPowerSaving,
              flag(d.powerSaving, s.dashboardOn, s.dashboardOff)),
        ])),
        const SizedBox(height: 12),
        // No health assertion or suggestion derived from stale values.
        if (observed != null && !_gate.isBusy && !_delayed)
          _buildAdvice(context, d),
        const SizedBox(height: 12),
        Card(child: ListTile(
          leading: const Icon(Icons.shield_outlined),
          title: Text(s.policyTitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => const ClientPolicyScreen())),
        )),
        Text(s.dashboardReadOnlyNotice),
      ]),
    );
  }
}
