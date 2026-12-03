import 'dart:io';

import 'package:flutter/services.dart';

enum ConfigJournalStatus {
  absent,
  empty,
  pending,
  unknown;

  static ConfigJournalStatus parse(Object? raw) => switch (raw) {
    'absent' => absent,
    'empty' => empty,
    'pending' => pending,
    _ => unknown,
  };

  static Future<ConfigJournalStatus> read() async {
    if (!Platform.isAndroid) return unknown;
    try {
      final raw = await const MethodChannel('traccar_client/enhanced_tracking')
          .invokeMethod<Object?>('getJournalStatus')
          .timeout(const Duration(seconds: 5));
      return parse(raw);
    } catch (_) {
      return unknown;
    }
  }
}

/// Refuse new configuration mutations and continuous Start when Android's
/// pending-intent journal is not demonstrably absent/empty. Read only:
/// never creates, clears or repairs the journal, and never gates Stop.
/// This is an observation, not atomic exclusion of native writers.
class ConfigRecoveryHold implements Exception {
  const ConfigRecoveryHold(this.status);
  final ConfigJournalStatus status;
}

class ConfigRecoveryGuard {
  static Future<void> requireClear({
    bool? android,
    Future<ConfigJournalStatus> Function()? read,
  }) async {
    // No native journal on iOS. This is not an iOS recovery guarantee.
    if (!(android ?? Platform.isAndroid)) return;
    ConfigJournalStatus status;
    try {
      status = await (read ?? ConfigJournalStatus.read)()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      status = ConfigJournalStatus.unknown;
    }
    if (status != ConfigJournalStatus.absent &&
        status != ConfigJournalStatus.empty) {
      throw ConfigRecoveryHold(status);
    }
  }
}
