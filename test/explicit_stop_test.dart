import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/explicit_stop.dart';

void main() {
  test('preference failure never suppresses native stop or watchdog cleanup', () async {
    final calls = <String>[];
    final outcome = await executeExplicitStop(
      stopNative: () async { calls.add('native'); },
      disableCommands: () async { calls.add('preferences'); throw StateError('disk'); },
      cancelWatchdog: () async { calls.add('watchdog'); },
    );
    expect(calls, ['native', 'preferences', 'watchdog']);
    expect(outcome, ExplicitStopOutcome.cleanupIncomplete);
  });

  test('native failure still runs both auxiliary operations and is not success', () async {
    var preferences = false;
    var watchdog = false;
    final outcome = await executeExplicitStop(
      stopNative: () => throw StateError('native unavailable'),
      disableCommands: () async { preferences = true; },
      cancelWatchdog: () async { watchdog = true; throw StateError('watchdog'); },
    );
    expect(preferences && watchdog, isTrue);
    expect(outcome, ExplicitStopOutcome.nativeUnconfirmed);
  });

  test('pending preference I/O does not delay native dispatch or watchdog cleanup', () async {
    final storage = Completer<void>();
    final cleanup = Completer<void>();
    var dispatched = false;
    var completed = false;
    final pending = executeExplicitStop(
      stopNative: () async { dispatched = true; },
      disableCommands: () => storage.future,
      cancelWatchdog: () async { cleanup.complete(); },
    ).then((result) { completed = true; return result; });
    await cleanup.future;
    expect(dispatched, isTrue);
    expect(completed, isFalse);
    storage.complete();
    expect(await pending, ExplicitStopOutcome.stopped);
  });

  test('watchdog waits until native stop has settled', () async {
    final native = Completer<void>();
    var cancelled = false;
    final pending = executeExplicitStop(
      stopNative: () => native.future,
      disableCommands: () async {},
      cancelWatchdog: () async { cancelled = true; },
    );
    await Future<void>.delayed(Duration.zero);
    expect(cancelled, isFalse);
    native.complete();
    expect(await pending, ExplicitStopOutcome.stopped);
    expect(cancelled, isTrue);
  });
}
