/// Verify a secure copy and an independent non-secret record marker before
/// deleting legacy credentials. Missing expected records fail closed.
/// An explicitly disabled password is represented by an empty secure record,
/// not by deletion; this distinguishes authorized removal from record loss.
class LocalPasswordStore {
  const LocalPasswordStore({
    required this.readSecure,
    required this.writeSecure,
    required this.readRecordExpected,
    required this.markRecordExpected,
    required this.readLegacySecure,
    required this.removeLegacySecure,
    required this.readLegacyPlain,
    required this.removeLegacyPlain,
  });

  final Future<String?> Function() readSecure;
  final Future<void> Function(String) writeSecure;
  final Future<bool> Function() readRecordExpected;
  final Future<void> Function() markRecordExpected;
  final Future<String?> Function() readLegacySecure;
  final Future<void> Function() removeLegacySecure;
  final Future<String?> Function() readLegacyPlain;
  final Future<void> Function() removeLegacyPlain;

  Future<void> _markAndVerify() async {
    if (!await readRecordExpected()) await markRecordExpected();
    if (!await readRecordExpected()) {
      throw StateError('Credential record marker verification failed');
    }
  }

  Future<String?> migrateAndRead() async {
    final expected = await readRecordExpected();
    final secure = await readSecure();
    final legacySecure = await readLegacySecure();
    final legacyPlain = await readLegacyPlain();
    if (expected && secure == null) {
      throw StateError('Expected credential record missing');
    }
    final candidates = [secure, legacySecure, legacyPlain]
        .whereType<String>().where((value) => value.isNotEmpty).toSet();
    if (candidates.length > 1 ||
        (expected && secure == '' && candidates.isNotEmpty)) {
      throw StateError('Conflicting local credentials');
    }
    final value = candidates.firstOrNull;
    if (value != null && secure != value) {
      await writeSecure(value);
      if (await readSecure() != value) {
        throw StateError('Secure credential verification failed');
      }
    }
    if (value != null || secure != null || expected) await _markAndVerify();
    if (legacyPlain != null) {
      await removeLegacyPlain();
      if (await readLegacyPlain() != null) {
        throw StateError('Legacy plaintext credential removal failed');
      }
    }
    if (legacySecure != null) {
      await removeLegacySecure();
      if (await readLegacySecure() != null) {
        throw StateError('Legacy secure credential removal failed');
      }
    }
    return value;
  }

  Future<void> replace(String value) async {
    await migrateAndRead();
    // Only the caller's explicitly authorized password-change path may write
    // an empty record. Never infer authorized removal from a missing key.
    await writeSecure(value);
    if (await readSecure() != value) {
      throw StateError('Secure credential verification failed');
    }
    await _markAndVerify();
  }
}

/// In-process throttling. Does not claim to resist process restarts.
class PasswordAttemptLimiter {
  PasswordAttemptLimiter({required this.now});
  final Duration Function() now;
  int _failures = 0;
  Duration? _until;

  bool get blocked {
    final until = _until;
    if (until == null) return false;
    if (now() < until) return true;
    _until = null;
    _failures = 0;
    return false;
  }

  void failed() {
    if (blocked) return;
    if (++_failures >= 5) _until = now() + const Duration(seconds: 30);
  }

  void succeeded() {
    _failures = 0;
    _until = null;
  }
}
