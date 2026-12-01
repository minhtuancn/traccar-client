import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/persistent_password_attempts.dart';

class Fixture {
  String? raw;
  bool expected = false;
  bool failWrite = false;
  bool failMarker = false;
  int wall = 100000;
  Duration mono = Duration.zero;

  PersistentPasswordAttempts reopen() => PersistentPasswordAttempts(
    read: () async => raw,
    write: (value) async { if (!failWrite) raw = value; },
    readExpected: () async => expected,
    markExpected: () async { if (!failMarker) expected = true; },
    wallMillis: () => wall,
    monotonicNow: () => mono,
  );
}

void main() {
  test('five reserved attempts survive restart and impose a cooldown', () async {
    final f = Fixture();
    for (var i = 0; i < 5; i++) {
      expect(await f.reopen().reserve(), isTrue);
    }
    expect(f.expected, isTrue);
    expect(await f.reopen().blocked(), isTrue);
    expect(await f.reopen().reserve(), isFalse);
    f.wall += 29999;
    expect(await f.reopen().reserve(), isFalse);
    f.wall++;
    expect(await f.reopen().blocked(), isFalse);
    expect(await f.reopen().reserve(), isTrue);
    expect(f.raw, 'retry-v1:1:130000:0');
  });

  test('reservation without comparison is not refunded', () async {
    final f = Fixture();
    expect(await f.reopen().reserve(), isTrue);
    expect(await f.reopen().reserve(), isTrue);
    expect(f.raw, 'retry-v1:2:100000:0');
  });

  test('successful comparison clears budget and local cooldown', () async {
    final f = Fixture();
    final limiter = f.reopen();
    for (var i = 0; i < 5; i++) {
      expect(await limiter.reserve(), isTrue);
    }
    await limiter.succeeded();
    expect(await limiter.blocked(), isFalse);
    expect(await f.reopen().reserve(), isTrue);
  });

  test('same-process monotonic cooldown resists forward clock jumps', () async {
    final f = Fixture();
    final limiter = f.reopen();
    for (var i = 0; i < 5; i++) {
      expect(await limiter.reserve(), isTrue);
    }
    f.wall += 90000;
    expect(await limiter.blocked(), isTrue);
    f.mono += const Duration(seconds: 30);
    expect(await limiter.reserve(), isTrue);
  });

  test('backwards clock fails closed until original time restored', () async {
    final f = Fixture();
    await f.reopen().reserve();
    f.wall--;
    await expectLater(f.reopen().reserve(), throwsStateError);
    f.wall++;
    expect(await f.reopen().reserve(), isTrue);
  });

  test('missing expected budget never resets remaining attempts', () async {
    final f = Fixture();
    await f.reopen().reserve();
    f.raw = null;
    await expectLater(f.reopen().blocked(), throwsStateError);
    await expectLater(f.reopen().reserve(), throwsStateError);
  });

  test('malformed and noncanonical records fail closed', () async {
    final f = Fixture()..expected = true;
    for (final raw in [
      '', 'retry-v2:0:100000:0', 'retry-v1:6:100000:0',
      'retry-v1:5:100000:0', 'retry-v1:1:100000:130000',
      'retry-v1:01:100000:0', 'retry-v1:0:-1:0',
      'retry-v1:0:9999999999999999:0',
    ]) {
      f.raw = raw;
      await expectLater(f.reopen().blocked(), throwsStateError);
    }
  });

  test('failed state write does not authorize a comparison', () async {
    final f = Fixture();
    await f.reopen().blocked();
    f.failWrite = true;
    await expectLater(f.reopen().reserve(), throwsStateError);
    expect(f.raw, 'retry-v1:0:100000:0');
  });

  test('marker failure denies attempt and later initialization can recover', () async {
    final f = Fixture()..failMarker = true;
    await expectLater(f.reopen().reserve(), throwsStateError);
    expect(f.raw, 'retry-v1:0:100000:0');
    f.failMarker = false;
    expect(await f.reopen().reserve(), isTrue);
    expect(f.expected, isTrue);
  });

  test('failed success reset does not forgive a reserved attempt', () async {
    final f = Fixture();
    await f.reopen().reserve();
    f.failWrite = true;
    await expectLater(f.reopen().succeeded(), throwsStateError);
    expect(f.raw, 'retry-v1:1:100000:0');
  });
}
