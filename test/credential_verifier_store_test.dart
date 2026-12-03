import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/credential_verifier_store.dart';
import 'package:traccar_client/local_password_store.dart';
import 'package:traccar_client/password_verifier.dart';

// Deliberately cheap deterministic test double, never used in production.
Future<List<int>> fakeDerive(String password, List<int> salt) async {
  final bytes = utf8.encode(password);
  return List.generate(32, (i) => (bytes[i % bytes.length] + salt[i % 16]) & 255);
}

class Fixture {
  String? old;
  String? plain;
  String? legacySecure;
  String? raw;
  bool oldExpected = false;
  bool expected = false;
  bool failMarker = false;
  bool failWrite = false;
  bool failDelete = false;
  late final legacy = LocalPasswordStore(
    readSecure: () async => old,
    writeSecure: (v) async { old = v; },
    readRecordExpected: () async => oldExpected,
    markRecordExpected: () async { oldExpected = true; },
    readLegacySecure: () async => legacySecure,
    removeLegacySecure: () async { legacySecure = null; },
    readLegacyPlain: () async => plain,
    removeLegacyPlain: () async { plain = null; },
  );
  CredentialVerifierStore reopen() => CredentialVerifierStore(
    legacy: legacy,
    readVerifier: () async => raw,
    writeVerifier: (v) async { if (!failWrite) raw = v; },
    readExpected: () async => expected,
    markExpected: () async { if (!failMarker) expected = true; },
    removeOldSecure: () async { if (!failDelete) old = null; },
    deriver: fakeDerive,
  );
}

void main() {
  test('fresh passwordless setup remains passwordless', () async {
    final f = Fixture();
    expect(await f.reopen().migrateAndRead(), isNull);
    expect(f.expected, isFalse);
  });
  test('migration validates verifier and removes plaintext copies', () async {
    final f = Fixture()..plain = 'legacy-test'..legacySecure = 'legacy-test';
    final record = (await f.reopen().migrateAndRead())!;
    expect(f.expected, isTrue);
    expect(f.oldExpected, isTrue);
    expect(f.old, isNull);
    expect(f.plain, isNull);
    expect(f.legacySecure, isNull);
    expect(f.raw, isNot(contains('legacy-test')));
    expect(await record.matches('legacy-test', deriver: fakeDerive), isTrue);
    expect(await record.matches('wrong', deriver: fakeDerive), isFalse);
    expect((await f.reopen().migrateAndRead())!.record, f.raw);
  });
  test('failed verifier write or marker preserves old password', () async {
    final f = Fixture()..old = 'legacy-test'..failWrite = true;
    await expectLater(f.reopen().migrateAndRead(), throwsStateError);
    expect(f.old, 'legacy-test');
    f.failWrite = false;
    f.failMarker = true;
    await expectLater(f.reopen().migrateAndRead(), throwsStateError);
    expect(f.old, 'legacy-test');
    f.failMarker = false;
    expect(await f.reopen().migrateAndRead(), isNotNull);
    expect(f.old, isNull);
  });
  test('incomplete old-key deletion can retry safely', () async {
    final f = Fixture()..old = 'legacy-test'..failDelete = true;
    await expectLater(f.reopen().migrateAndRead(), throwsStateError);
    expect(f.expected, isTrue);
    expect(f.old, 'legacy-test');
    f.failDelete = false;
    expect(await f.reopen().migrateAndRead(), isNotNull);
    expect(f.old, isNull);
  });
  test('lost or invalid expected verifier cannot unlock', () async {
    final f = Fixture();
    await f.reopen().replace('test');
    f.raw = null;
    f.old = 'stale';
    await expectLater(f.reopen().migrateAndRead(), throwsStateError);
    f.raw = 'invalid';
    await expectLater(f.reopen().migrateAndRead(), throwsFormatException);
  });
  test('conflicting surviving plaintext cannot be silently removed', () async {
    final f = Fixture();
    await f.reopen().replace('test');
    f.old = 'wrong';
    await expectLater(f.reopen().migrateAndRead(), throwsStateError);
    expect(f.old, 'wrong');
  });
  test('explicit disable is durable and missing disabled record fails closed', () async {
    final f = Fixture();
    await f.reopen().replace('test');
    await f.reopen().replace('');
    expect((await f.reopen().migrateAndRead())!.disabled, isTrue);
    expect(f.raw, PasswordVerifier.disabledRecord);
    f.raw = null;
    await expectLater(f.reopen().migrateAndRead(), throwsStateError);
  });
  test('legacy explicit disable migrates without deleting the record', () async {
    final f = Fixture()..old = ''..oldExpected = true;
    expect((await f.reopen().migrateAndRead())!.disabled, isTrue);
    expect(f.expected, isTrue);
    expect(f.old, isNull);
  });
  test('random salts differ and malformed records are rejected', () async {
    final a = await PasswordVerifier.create('test', deriver: fakeDerive);
    final b = await PasswordVerifier.create('test', deriver: fakeDerive);
    expect(a.record, isNot(b.record));
    expect(() => PasswordVerifier.parse(a.record.replaceFirst('600000', '1')),
        throwsFormatException);
    expect(() => PasswordVerifier.parse('pbkdf2-sha256-v1:600000:AA==:AA=='),
        throwsFormatException);
  });
  test('PBKDF2 matches independent 600000-round SHA256 reference', () async {
    final derived = await PasswordVerifier.derive('zalgps-test', List.generate(16, (i) => i));
    expect(base64Url.encode(derived), 'qOc3uqvuZXpMAZ5AZ9MpVMOtLmpDO8lRX3WLRCQ1J4k=');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
