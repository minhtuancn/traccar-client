import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/local_password_store.dart';

class FakeStore {
  String? secure;
  String? legacySecure;
  String? legacyPlain;
  bool failWrite = false;
  bool failRead = false;
  bool expected = false;
  bool failMark = false;
  bool failDeleteLegacySecure = false;
  bool failDeleteLegacyPlain = false;
  late final store = LocalPasswordStore(
    readSecure: () async {
      if (failRead) throw StateError('unavailable');
      return secure;
    },
    writeSecure: (v) async { if (!failWrite) secure = v; },
    readRecordExpected: () async => expected,
    markRecordExpected: () async { if (!failMark) expected = true; },
    readLegacySecure: () async => legacySecure,
    removeLegacySecure: () async { if (!failDeleteLegacySecure) legacySecure = null; },
    readLegacyPlain: () async => legacyPlain,
    removeLegacyPlain: () async { if (!failDeleteLegacyPlain) legacyPlain = null; },
  );
}

void main() {
  test('migration verifies secure copy, preserves credential across reopen', () async {
    final f = FakeStore()..legacyPlain = 'old-test';
    expect(await f.store.migrateAndRead(), 'old-test');
    expect(f.secure, 'old-test');
    expect(f.expected, isTrue);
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
    expect(f.secure, '');
    expect(f.expected, isTrue);
    expect(await f.store.migrateAndRead(), isNull);
  });
  test('fresh passwordless install does not create a credential marker', () async {
    final f = FakeStore();
    expect(await f.store.migrateAndRead(), isNull);
    expect(f.expected, isFalse);
  });
  test('missing expected secure record never unlocks or trusts stale legacy', () async {
    final f = FakeStore()..legacyPlain = 'old-test';
    await f.store.migrateAndRead();
    f.secure = null;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    f.legacySecure = 'stale';
    await expectLater(f.store.migrateAndRead(), throwsStateError);
  });
  test('marker write failure preserves legacy credential for retry', () async {
    final f = FakeStore()..legacyPlain = 'old-test'..failMark = true;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    expect(f.legacyPlain, 'old-test');
    expect(f.secure, 'old-test');
    f.failMark = false;
    expect(await f.store.migrateAndRead(), 'old-test');
    expect(f.expected, isTrue);
    expect(f.legacyPlain, isNull);
  });
  test('legacy removal requires readback and retries after failure', () async {
    final f = FakeStore()
      ..legacyPlain = 'old-test'
      ..legacySecure = 'old-test'
      ..failDeleteLegacyPlain = true;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    expect(f.expected, isTrue);
    expect(f.legacyPlain, 'old-test');
    f.failDeleteLegacyPlain = false;
    f.failDeleteLegacySecure = true;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    expect(f.legacyPlain, isNull);
    expect(f.legacySecure, 'old-test');
    f.failDeleteLegacySecure = false;
    expect(await f.store.migrateAndRead(), 'old-test');
    expect(f.legacySecure, isNull);
  });
  test('disabled password marker distinguishes removal from storage loss', () async {
    final f = FakeStore();
    await f.store.replace('test');
    await f.store.replace('');
    expect(await f.store.migrateAndRead(), isNull);
    f.legacyPlain = 'stale';
    await expectLater(f.store.migrateAndRead(), throwsStateError);
    f.legacyPlain = null;
    f.secure = null;
    await expectLater(f.store.migrateAndRead(), throwsStateError);
  });
  test('failed explicit replacement never reports success', () async {
    final f = FakeStore();
    await f.store.replace('old-test');
    f.failWrite = true;
    await expectLater(f.store.replace(''), throwsStateError);
    expect(await f.store.migrateAndRead(), 'old-test');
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
