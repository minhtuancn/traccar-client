import 'local_password_store.dart';
import 'password_verifier.dart';

/// Migrate to a distinct verifier key so a legacy password resembling an
/// encoded verifier is never interpreted as one. All operations are owned
/// by PasswordService's serialized authentication/change path.
class CredentialVerifierStore {
  const CredentialVerifierStore({
    required this.legacy,
    required this.readVerifier,
    required this.writeVerifier,
    required this.readExpected,
    required this.markExpected,
    required this.removeOldSecure,
    this.deriver = PasswordVerifier.derive,
  });

  final LocalPasswordStore legacy;
  final Future<String?> Function() readVerifier;
  final Future<void> Function(String) writeVerifier;
  final Future<bool> Function() readExpected;
  final Future<void> Function() markExpected;
  final Future<void> Function() removeOldSecure;
  final PasswordDeriver deriver;

  Future<void> _persist(PasswordVerifier verifier) async {
    await writeVerifier(verifier.record);
    if (await readVerifier() != verifier.record) {
      throw StateError('Credential verifier write not confirmed');
    }
  }

  Future<void> _mark() async {
    if (!await readExpected()) await markExpected();
    if (!await readExpected()) throw StateError('Credential marker not confirmed');
    // Retain the v1 marker so a downgrade cannot silently unlock.
    if (!await legacy.readRecordExpected()) await legacy.markRecordExpected();
    if (!await legacy.readRecordExpected()) throw StateError('Legacy marker not confirmed');
  }

  Future<void> _cleanup(PasswordVerifier verifier) async {
    // Validate every surviving copy before deleting any of them.
    final oldSecure = await legacy.readSecure();
    final oldLegacySecure = await legacy.readLegacySecure();
    final oldLegacyPlain = await legacy.readLegacyPlain();
    final candidates = {
      if (oldSecure != null) oldSecure,
      if (oldLegacySecure != null && oldLegacySecure.isNotEmpty) oldLegacySecure,
      if (oldLegacyPlain != null && oldLegacyPlain.isNotEmpty) oldLegacyPlain,
    };
    for (final candidate in candidates) {
      if (!await verifier.matches(candidate, deriver: deriver)) {
        throw StateError('Conflicting credential records');
      }
    }
    await _mark();
    if (oldLegacyPlain != null) {
      await legacy.removeLegacyPlain();
      if (await legacy.readLegacyPlain() != null) throw StateError('Plain credential remains');
    }
    if (oldLegacySecure != null) {
      await legacy.removeLegacySecure();
      if (await legacy.readLegacySecure() != null) throw StateError('Legacy credential remains');
    }
    if (oldSecure != null) {
      await removeOldSecure();
      if (await legacy.readSecure() != null) throw StateError('Old credential remains');
    }
  }

  Future<PasswordVerifier?> migrateAndRead() async {
    final expected = await readExpected();
    final raw = await readVerifier();
    if (raw != null) {
      final verifier = PasswordVerifier.parse(raw);
      await _cleanup(verifier);
      return verifier;
    }
    if (expected) throw StateError('Expected credential verifier missing');
    final password = await legacy.migrateAndRead();
    // A previously authorized empty record must survive migration too.
    if (password == null && await legacy.readSecure() == null) return null;
    final verifier = await PasswordVerifier.create(password ?? '', deriver: deriver);
    await _persist(verifier);
    await _cleanup(verifier);
    return verifier;
  }

  Future<void> replace(String password) async {
    await migrateAndRead();
    final verifier = await PasswordVerifier.create(password, deriver: deriver);
    await _persist(verifier);
    await _mark();
  }
}
