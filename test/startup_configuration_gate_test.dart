import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/config_journal_status.dart';
import 'package:traccar_client/startup_configuration_gate.dart';

void main() {
  test('pending or unknown journal blocks both startup writers', () async {
    for (final status in [ConfigJournalStatus.pending, ConfigJournalStatus.unknown]) {
      var writes = 0;
      await expectLater(initializeStartupConfiguration(
        initializePreferences: () async { writes++; },
        initializeSdk: () async { writes++; },
        requireClear: () => ConfigRecoveryGuard.requireClear(android: true, read: () async => status),
      ), throwsA(isA<ConfigRecoveryHold>()));
      expect(writes, 0);
    }
  });
  test('journal change during preference initialization blocks SDK writes', () async {
    var status = ConfigJournalStatus.empty;
    var sdkWrites = 0;
    await expectLater(initializeStartupConfiguration(
      initializePreferences: () async { status = ConfigJournalStatus.pending; },
      initializeSdk: () async { sdkWrites++; },
      requireClear: () => ConfigRecoveryGuard.requireClear(android: true, read: () async => status),
    ), throwsA(isA<ConfigRecoveryHold>()));
    expect(sdkWrites, 0);
  });
  test('clear startup performs ordered observations and writers', () async {
    final events = <String>[];
    await initializeStartupConfiguration(
      initializePreferences: () async { events.add('preferences'); },
      initializeSdk: () async { events.add('sdk'); },
      requireClear: () async { events.add('observe'); },
    );
    expect(events, ['observe', 'preferences', 'observe', 'sdk']);
  });
}
