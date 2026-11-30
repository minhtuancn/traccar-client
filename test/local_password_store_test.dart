import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/local_password_store.dart';

class FakeStore {
  String? secure;
  String? legacySecure;
  String? legacyPlain;
  bool failWrite = false;
  bool failRead = false;
  late final store = LocalPasswordStore(
    readSecure: () async {
      if (failRead) throw StateError('unavailable');
      return secure;
    },
    writeSecure: (v) async { if (!failWrite) secure = v; },
    removeSecure: () async { secure = null; },
    readLegacySecure: () async => legacySecure,
    removeLegacySecure: () async { legacySecure = null; },
    readLegacyPlain: () async => legacyPlain,
    removeLegacyPlain: () async { legacyPlain = null; },
  );
}

void main() {
  test('migration verifies secure copy, preserves credential across reopen', () async {
    final f = FakeStore()..legacyPlain = 'old-test';
    expect(await f.store.migrateAndRead(), 'old-test');
    expect(f.secure, 'old-test');
    expect(f.legacyPlain, isNull);
    expect(await f.store.migrateAndRead(), 'old-test');
  });
  test('old secure value is migrated without downgrading storage', () async {
    final f = FakeStore()..legacySecure = 'legacy-test';
    expect(await f.store.migrateAndRead(), 'legacy-test');
    expect(f.secure, 'legacy-test');
    expect(f.legacySecure, isNull);
  });
  test('conflict, unavailable storage or failed write cannot unlock', () async {
    final f = FakeStore()..legacyPlain = 'one'..legacySecure = 'two';
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    expect(f.legacyPlain, 'one');
    expect(f.legacySecure, 'two');
    f.legacySecure = null;
    f.failWrite = true;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    expect(f.legacyPlain, 'one');
    f.failRead = true;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    expect(f.legacyPlain, 'one');
  });
  test('explicit replacement and removal use secure store only', () async {
    final f = FakeStore()..legacyPlain = 'old';
    await f.store.replace('new-test');
    expect(f.secure, 'new-test');
    expect(f.legacyPlain, isNull);
    await f.store.replace('');
    expect(await f.store.migrateAndRead(), isNull);
  });
  test('five wrong attempts block for 30 seconds; success resets', () {
    var now = Duration.zero;
    final limiter = PasswordAttemptLimiter(now: () => now);
    for (var i = 0; i < 4; i++) {
      limiter.failed();
      expect(limiter.blocked, isFalse);
    }
    limiter.failed();
    expect(limiter.blocked, isTrue);
    now += const Duration(seconds: 29);
    expect(limiter.blocked, isTrue);
    now += const Duration(seconds: 1);
    expect(limiter.blocked, isFalse);
    limiter.failed();
    limiter.succeeded();
    expect(limiter.blocked, isFalse);
  });
}
