/// Migration is restart-safe: verify the new secure copy before removing
/// legacy values. Conflicting credentials are never silently overwritten.
class LocalPasswordStore {
  const LocalPasswordStore({
    required this.readSecure,
    required this.writeSecure,
    required this.removeSecure,
    required this.readLegacySecure,
    required this.removeLegacySecure,
    required this.readLegacyPlain,
    required this.removeLegacyPlain,
  });

  final Future<String?> Function() readSecure;
  final Future<void> Function(String) writeSecure;
  final Future<void> Function() removeSecure;
  final Future<String?> Function() readLegacySecure;
  final Future<void> Function() removeLegacySecure;
  final Future<String?> Function() readLegacyPlain;
  final Future<void> Function() removeLegacyPlain;

  Future<String?> migrateAndRead() async {
    final secure = await readSecure();
    final legacySecure = await readLegacySecure();
    final legacyPlain = await readLegacyPlain();
    final candidates = [secure, legacySecure, legacyPlain]
        .whereType<String>().where((value) => value.isNotEmpty).toSet();
    if (candidates.length > 1) {
      throw StateError('Conflicting local credentials');
    }
    final value = candidates.firstOrNull;
    if (value != null && secure != value) {
      await writeSecure(value);
      if (await readSecure() != value) {
        throw StateError('Secure credential verification failed');
      }
    }
    if (legacyPlain != null) await removeLegacyPlain();
    if (legacySecure != null) await removeLegacySecure();
    return value;
  }

  Future<void> replace(String value) async {
    await migrateAndRead();
    if (value.isEmpty) {
      await removeSecure();
      if (await readSecure() != null) throw StateError('Credential removal failed');
    } else {
      await writeSecure(value);
      if (await readSecure() != value) throw StateError('Credential verification failed');
    }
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
