import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart';

import 'admin_authorization.dart';
import 'geolocation_service.dart';
import 'grant_privacy_gate.dart';
import 'l10n/app_localizations.dart';
import 'password_service.dart';

/// Raw SDK logs are not part of the public operational status screen.
class TechnicalLogsScreen extends StatelessWidget {
  const TechnicalLogsScreen({super.key, required this.grant});
  final AdminGrant grant;

  @override
  Widget build(BuildContext context) => GrantPrivacyGate(
    changes: PasswordService.authorizationChanges,
    remaining: () => PasswordService.remaining(grant, AdminScope.logs),
    unlocked: (_) => _LogsContent(grant: grant),
    locked: (context) => Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context)!.technicalLogsTitle)),
      body: Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(AppLocalizations.of(context)!.technicalLogsLocked,
            textAlign: TextAlign.center),
      )),
    ),
  );
}

class _LogsContent extends StatefulWidget {
  const _LogsContent({required this.grant});
  final AdminGrant grant;

  @override
  State<_LogsContent> createState() => _LogsContentState();
}

class _LogsContentState extends State<_LogsContent> {
  List<LogEntry> _logs = const [];
  bool _busy = false;
  bool _failed = false;
  bool _confirmClear = false;
  bool get _valid => mounted && PasswordService.valid(widget.grant, AdminScope.logs);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (!_valid || _busy) return;
    setState(() { _busy = true; _failed = false; });
    try {
      PasswordService.require(widget.grant, AdminScope.logs);
      final logs = await GeolocationService.tracker.getLogs().timeout(const Duration(seconds: 10));
      if (_valid) setState(() => _logs = logs.reversed.toList(growable: false));
    } catch (_) {
      if (_valid) setState(() { _failed = true; _logs = const []; });
    } finally {
      if (_valid) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    if (!_valid || _busy || _logs.isEmpty) return;
    final text = _logs.reversed.map((e) =>
      '${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(e.time))} ${e.message}'
    ).join('\n');
    try {
      final box = context.findRenderObject() as RenderBox;
      PasswordService.require(widget.grant, AdminScope.logs);
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(utf8.encode(text), mimeType: 'text/plain')],
        fileNameOverrides: const ['logs.txt'],
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ));
    } catch (_) {
      if (_valid) setState(() => _failed = true);
    }
  }

  Future<void> _clear() async {
    if (!_valid || _busy || !_confirmClear) return;
    setState(() { _busy = true; _confirmClear = false; _failed = false; });
    try {
      PasswordService.require(widget.grant, AdminScope.logs);
      await GeolocationService.tracker.clearLogs();
      if (_valid) setState(() => _logs = const []);
    } catch (_) {
      if (_valid) setState(() => _failed = true);
    } finally {
      if (_valid) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(s.technicalLogsTitle), actions: [
        IconButton(tooltip: s.dashboardRefresh, onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh)),
        IconButton(tooltip: s.technicalLogsShare,
            onPressed: _busy || _logs.isEmpty || _confirmClear ? null : _share,
            icon: const Icon(Icons.share)),
        IconButton(tooltip: s.technicalLogsClear, onPressed: _busy ? null :
            () => setState(() => _confirmClear = true), icon: const Icon(Icons.delete_outline)),
      ]),
      body: Column(children: [
        if (_busy) const LinearProgressIndicator(),
        if (_failed) ListTile(title: Text(s.statusRefreshStale)),
        if (_confirmClear) Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text(s.technicalLogsClearConfirm),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: () => setState(() => _confirmClear = false),
                  child: Text(s.cancelButton)),
              FilledButton(onPressed: _clear, child: Text(s.technicalLogsClear)),
            ]),
          ]),
        )),
        if (_logs.isEmpty && !_busy) Padding(
          padding: const EdgeInsets.all(24), child: Text(s.technicalLogsEmpty)),
        Expanded(child: ListView.builder(
          itemCount: _logs.length,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            child: Text('${DateFormat('HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(_logs[i].time))} ${_logs[i].message}',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
          ),
        )),
      ]),
    );
  }
}
