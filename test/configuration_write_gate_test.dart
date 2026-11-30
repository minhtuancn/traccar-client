import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/configuration_write_gate.dart';

void main() {
  test('holds exclusive ownership until asynchronous SDK work finishes', () async {
    final gate = ConfigurationWriteGate();
    final entered = Completer<void>();
    final release = Completer<void>();
    final events = <String>[];
    final first = gate.run(() async {
      events.add('preferences');
      entered.complete();
      await release.future;
      events.add('sdk');
      return 1;
    });
    final second = gate.run(() async {
      events.add('next');
      return 2;
    });
    await entered.future;
    expect(events, ['preferences']);
    release.complete();
    expect(await first, 1);
    expect(await second, 2);
    expect(events, ['preferences', 'sdk', 'next']);
  });

  test('observation generation changes even for completed writes and stops', () async {
    final gate = ConfigurationWriteGate();
    final initial = gate.observationEpoch;
    final write = gate.run(() async {});
    expect(gate.isBusy, isTrue);
    expect(gate.observationEpoch, greaterThan(initial));
    await write;
    expect(gate.isBusy, isFalse);
    final afterWrite = gate.observationEpoch;
    await gate.runStop(() async {});
    expect(gate.observationEpoch, greaterThan(afterWrite));
    expect(gate.isBusy, isFalse);
  });

  test('failure reaches the caller and subsequent work can proceed', () async {
    final gate = ConfigurationWriteGate();
    final failed = gate.run<void>(() async => throw StateError('write failed'));
    final expectation = expectLater(failed, throwsStateError);
    final next = gate.run(() async => 42);
    await expectation;
    expect(await next, 42);
  });

  test('synchronous exceptions also release ownership', () async {
    final gate = ConfigurationWriteGate();
    final failed = gate.run<void>(() => throw StateError('invalid write'));
    await expectLater(failed, throwsStateError);
    expect(await gate.run(() async => 'ok'), 'ok');
  });
}
