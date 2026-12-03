import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/configuration_write_gate.dart';

void main() {
  test('stop bypasses an in-flight configuration; start is not deferred', () async {
    final gate = ConfigurationWriteGate();
    final entered = Completer<void>();
    final release = Completer<void>();
    final events = <String>[];
    final write = gate.run(() async {
      events.add('write');
      entered.complete();
      await release.future;
      events.add('write complete');
    });
    await entered.future;
    expect(await gate.runStart(
      start: () async { events.add('unexpected start'); },
      stop: () async { events.add('unexpected stop'); },
    ), isFalse);
    await gate.runStop(() async { events.add('stop'); });
    expect(events, ['write', 'stop']);
    release.complete();
    await write;
    expect(events, ['write', 'stop', 'write complete']);
  });

  test('stop during start reasserts stop before releasing ownership', () async {
    final gate = ConfigurationWriteGate();
    final entered = Completer<void>();
    final release = Completer<void>();
    final events = <String>[];
    Future<void> stop() async { events.add('stop'); }
    final start = gate.runStart(start: () async {
      events.add('start');
      entered.complete();
      await release.future;
      events.add('start complete');
    }, stop: stop);
    await entered.future;
    await gate.runStop(stop);
    final laterWrite = gate.run(() async { events.add('next write'); });
    expect(await gate.runStart(start: () async {}, stop: stop), isFalse);
    release.complete();
    expect(await start, isFalse);
    await laterWrite;
    expect(events, ['start', 'stop', 'start complete', 'stop', 'next write']);
    expect(await gate.runStart(start: () async {}, stop: stop), isTrue);
  });

  test('stop invalidates a start that has not entered the callback', () async {
    final gate = ConfigurationWriteGate();
    var starts = 0;
    final start = gate.runStart(
      start: () async { starts++; },
      stop: () async {},
    );
    await gate.runStop(() async {});
    expect(await start, isFalse);
    expect(starts, 0);
  });

  test('an interrupted failing start also reasserts stop', () async {
    final gate = ConfigurationWriteGate();
    final entered = Completer<void>();
    final release = Completer<void>();
    var stops = 0;
    Future<void> stop() async { stops++; }
    final started = gate.runStart(start: () async {
      entered.complete();
      await release.future;
      throw StateError('start failed');
    }, stop: stop);
    final error = expectLater(started, throwsStateError);
    await entered.future;
    await gate.runStop(stop);
    release.complete();
    await error;
    expect(stops, 2);
    expect(await gate.runStart(start: () async {}, stop: stop), isTrue);
  });

  test('writes wait for stop; stop failure does not deadlock the owner', () async {
    final gate = ConfigurationWriteGate();
    final entered = Completer<void>();
    final release = Completer<void>();
    final stopped = gate.runStop(() async {
      entered.complete();
      await release.future;
      throw StateError('stop failed');
    });
    final error = expectLater(stopped, throwsStateError);
    await entered.future;
    var wrote = false;
    final write = gate.run(() async { wrote = true; });
    await Future<void>.delayed(Duration.zero);
    expect(wrote, isFalse);
    release.complete();
    await error;
    await write;
    expect(wrote, isTrue);
  });
  test('Stop during authentication invalidates earlier Start intent', () async {
    final gate = ConfigurationWriteGate();
    final previous = gate.stopEpoch;
    await gate.runStop(() async {});
    var starts = 0;
    expect(await gate.runStart(
      expectedStopEpoch: previous,
      start: () async { starts++; },
      stop: () async {},
    ), isFalse);
    expect(starts, 0);
    expect(await gate.runStart(
      expectedStopEpoch: gate.stopEpoch,
      start: () async { starts++; },
      stop: () async {},
    ), isTrue);
    expect(starts, 1);
  });
}
