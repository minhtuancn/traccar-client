import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'config_consistency_status.dart';
import 'config_journal_status.dart';
import 'enhanced_tracking_service.dart';
import 'admin_authorization.dart';
import 'password_service.dart';
import 'technical_logs_screen.dart';
import 'l10n/app_localizations.dart';
import 'status_refresh_gate.dart';

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  static final _fullFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

  EnhancedTrackingStatus? _enhancedStatus;
  ConfigJournalStatus _journalStatus = ConfigJournalStatus.unknown;
  ConfigConsistencyStatus _consistency = ConfigConsistencyStatus.unknown;
  Timer? _refreshTimer;
  final _refreshGate = StatusRefreshGate();
  bool _refreshFailed = false;
  Timer? _slowOperationTimer;

  void _watchSlowOperation() {
    _slowOperationTimer?.cancel();
    _slowOperationTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) setState(() => _refreshFailed = true);
    });
  }

  void _finishOperation() {
    _slowOperationTimer?.cancel();
    _slowOperationTimer = null;
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _slowOperationTimer?.cancel();
    _refreshGate.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshGate.isBusy || !mounted) return;
    try {
      await _refreshGate.run(() async {
        setState(() {});
        _watchSlowOperation();
        final status = await EnhancedTrackingService.getStatus();
        final journalStatus = await ConfigJournalStatus.read();
        final consistency = await ConfigConsistencyStatus.read();
        if (!mounted) return;
        setState(() {
          _enhancedStatus = status;
          _journalStatus = journalStatus;
          _consistency = consistency;
          _refreshFailed = false;
        });
      });
    } catch (_) {
      if (mounted) setState(() {
        _refreshFailed = true;
        _journalStatus = ConfigJournalStatus.unknown;
        _consistency = ConfigConsistencyStatus.unknown;
      });
    } finally {
      _finishOperation();
    }
  }

  Future<void> _openTechnicalLogs() async {
    final grant = await PasswordService.authorize(context, AdminScope.logs);
    if (grant == null || !mounted) {
      PasswordService.revoke(grant);
      return;
    }
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        allowSnapshotting: false,
        builder: (_) => TechnicalLogsScreen(grant: grant),
      ));
    } finally {
      PasswordService.revoke(grant);
    }
  }

  String _formatLastSuccessfulSync(EnhancedTrackingStatus status) {
    final timestamp = status.lastSuccessfulSyncMillis;
    if (timestamp == null) return AppLocalizations.of(context)!.statusNever;
    return _fullFormat.format(DateTime.fromMillisecondsSinceEpoch(timestamp));
  }

  Widget _buildEnhancedStatus() {
    final strings = AppLocalizations.of(context)!;
    final status = _enhancedStatus;
    if (status == null) return const SizedBox.shrink();
    final profile = switch (status.profile.toLowerCase()) {
      'driving' => strings.statusProfileDriving,
      'walking' => strings.statusProfileWalking,
      'stationary' => strings.statusProfileStationary,
      'charging' => strings.statusProfileCharging,
      'battery_saver' || 'batterysaver' => strings.statusProfileBatterySaver,
      _ => strings.dashboardUnknown,
    };
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.route),
              title: Text(strings.statusTrackingProfile),
              trailing: Text(profile),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.sync),
              title: Text(strings.statusSmartSync),
              subtitle: Text(
                status.adaptiveEnabled
                    ? strings.statusAdaptiveEnabled
                    : strings.statusAdaptiveDisabled,
              ),
              trailing: Text(switch (status.syncMode) {
                'instant' => strings.statusSyncInstant,
                'batch' => strings.statusSyncBatch,
                'offline' => strings.statusSyncOffline,
                _ => strings.dashboardUnknown,
              }),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.pending_actions),
              title: Text(strings.statusQueuedPositions),
              trailing: Text(status.pendingPositionCount.toString()),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.cloud_done),
              title: Text(strings.statusLastSync),
              subtitle: Text(_formatLastSuccessfulSync(status)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final busy = _refreshGate.isBusy;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.statusTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: busy ? null : _refresh,
          ),
        ],
      ),
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(),
          if (_refreshFailed)
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(strings.statusRefreshStale),
            ),
          Expanded(
            child: ListView(
              children: [
                    if (Platform.isAndroid)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.storage),
                        title: Text(strings.statusConfigJournal),
                        subtitle: Text(switch (_refreshFailed || busy
                            ? ConfigJournalStatus.unknown : _journalStatus) {
                          ConfigJournalStatus.absent => strings.statusJournalAbsent,
                          ConfigJournalStatus.empty => strings.statusJournalEmpty,
                          ConfigJournalStatus.pending => strings.statusJournalPending,
                          ConfigJournalStatus.unknown => strings.statusJournalUnknown,
                        }),
                      ),
                    if (Platform.isAndroid)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.fact_check_outlined),
                        title: Text(strings.statusConfigConsistency),
                        subtitle: Text(switch (_refreshFailed || busy
                            ? ConfigConsistencyStatus.unknown : _consistency) {
                          ConfigConsistencyStatus.matched => strings.statusConfigMatched,
                          ConfigConsistencyStatus.different => strings.statusConfigDifferent,
                          ConfigConsistencyStatus.unknown => strings.statusConfigUnknown,
                        }),
                      ),
                    _buildEnhancedStatus(),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: Text(strings.technicalLogsTitle),
                      subtitle: Text(strings.technicalLogsNotice),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openTechnicalLogs,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
