import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/config_journal_status.dart';

void main() {
  test('journal status decodes only explicit native states', () {
    expect(ConfigJournalStatus.parse('absent'), ConfigJournalStatus.absent);
    expect(ConfigJournalStatus.parse('empty'), ConfigJournalStatus.empty);
    expect(ConfigJournalStatus.parse('pending'), ConfigJournalStatus.pending);
    for (final value in [null, false, 0, {}, 'ok', 'unknown']) {
      expect(ConfigJournalStatus.parse(value), ConfigJournalStatus.unknown);
    }
  });
  test('Android guard permits only absent and empty observations', () async {
    for (final status in [ConfigJournalStatus.absent, ConfigJournalStatus.empty]) {
      await ConfigRecoveryGuard.requireClear(android: true, read: () async => status);
    }
    for (final status in [ConfigJournalStatus.pending, ConfigJournalStatus.unknown]) {
      await expectLater(
        ConfigRecoveryGuard.requireClear(android: true, read: () async => status),
        throwsA(isA<ConfigRecoveryHold>().having((e) => e.status, 'status', status)),
      );
    }
  });

  test('failed or timed out read is unknown and cannot authorize a write', () async {
    for (final error in [StateError('unavailable'), TimeoutException('unavailable')]) {
      await expectLater(
        ConfigRecoveryGuard.requireClear(android: true, read: () async => throw error),
        throwsA(isA<ConfigRecoveryHold>().having(
            (e) => e.status, 'status', ConfigJournalStatus.unknown)),
      );
    }
  });

  test('each operation observes the journal again, with no cached clear state', () async {
    var status = ConfigJournalStatus.empty;
    Future<ConfigJournalStatus> read() async => status;
    await ConfigRecoveryGuard.requireClear(android: true, read: read);
    status = ConfigJournalStatus.pending;
    await expectLater(ConfigRecoveryGuard.requireClear(android: true, read: read),
        throwsA(isA<ConfigRecoveryHold>()));
  });

  test('iOS does not query the unsupported Android journal channel', () async {
    var reads = 0;
    await ConfigRecoveryGuard.requireClear(android: false, read: () async {
      reads++;
      return ConfigJournalStatus.unknown;
    });
    expect(reads, 0);
  });
}
