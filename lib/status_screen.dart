import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart';

import 'config_consistency_status.dart';
import 'config_journal_status.dart';
import 'enhanced_tracking_service.dart';
import 'geolocation_service.dart';
import 'l10n/app_localizations.dart';
import 'status_refresh_gate.dart';

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  static final _displayFormat = DateFormat('HH:mm:ss');
  static final _fullFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

  List<LogEntry> _logs = const [];
  EnhancedTrackingStatus? _enhancedStatus;
  ConfigJournalStatus _journalStatus = ConfigJournalStatus.unknown;
  ConfigConsistencyStatus _consistency = ConfigConsistencyStatus.unknown;
  Timer? _refreshTimer;
  final _refreshGate = StatusRefreshGate();
  bool _refreshFailed = false;
  bool _clearFailed = false;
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
        final logs = await GeolocationService.tracker.getLogs();
        final status = await EnhancedTrackingService.getStatus();
        final journalStatus = await ConfigJournalStatus.read();
        final consistency = await ConfigConsistencyStatus.read();
        if (!mounted) return;
        setState(() {
          _logs = logs.reversed.toList(growable: false);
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

  Future<void> _shareLogs() async {
    if (_logs.isEmpty) return;
    final text = _logs.reversed.map((entry) {
      final t = DateTime.fromMillisecondsSinceEpoch(entry.time);
      return '${_fullFormat.format(t)} ${entry.message}';
    }).join('\n');
    final box = context.findRenderObject() as RenderBox;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(utf8.encode(text), mimeType: 'text/plain')],
        fileNameOverrides: const ['logs.txt'],
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _clearLogs() async {
    if (_refreshGate.isBusy || !mounted) return;
    // Share the same gate as periodic/manual refresh. Never allow a delayed
    // refresh to overwrite a successful clear with an older log snapshot.
    try {
      await _refreshGate.run(() async {
        setState(() => _clearFailed = false);
        _watchSlowOperation();
        await GeolocationService.tracker.clearLogs();
        if (!mounted) return;
        setState(() => _logs = const []);
      });
    } catch (_) {
      if (mounted) setState(() => _clearFailed = true);
    } finally {
      _finishOperation();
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
              trailing: Text(status.profile.toUpperCase()),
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
              trailing: Text(status.syncMode.toUpperCase()),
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
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: busy || _logs.isEmpty ? null : _shareLogs,
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: busy ? null : _clearLogs,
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
          if (_clearFailed)
            ListTile(
              leading: const Icon(Icons.error_outline),
              title: Text(strings.statusClearFailed),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: _logs.length + 1,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return Column(children: [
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
                  ]);
                }
                final entry = _logs[index - 1];
                final t = DateTime.fromMillisecondsSinceEpoch(entry.time);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    '${_displayFormat.format(t)} ${entry.message}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
