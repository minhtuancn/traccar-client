/// Local retry budget that survives ordinary process restarts. The caller
/// must serialize operations. It is not a trusted-clock or anti-tamper service.
class PersistentPasswordAttempts {
  PersistentPasswordAttempts({
    required this.read,
    required this.write,
    required this.readExpected,
    required this.markExpected,
    required this.wallMillis,
    required this.monotonicNow,
  });

  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  final Future<bool> Function() readExpected;
  final Future<void> Function() markExpected;
  final int Function() wallMillis;
  final Duration Function() monotonicNow;
  static const maxAttempts = 5;
  static const cooldownMillis = 30000;
  static const _maxMillis = 8640000000000000;
  Duration? _localDeadline;

  Future<void> _persist(_Budget state) async {
    final raw = state.encode();
    await write(raw);
    if (await read() != raw) throw StateError('Retry state write unconfirmed');
    if (!await readExpected()) await markExpected();
    if (!await readExpected()) throw StateError('Retry state marker unconfirmed');
  }

  int _now() {
    final now = wallMillis();
    if (now < 0 || now > _maxMillis - cooldownMillis) {
      throw StateError('Invalid retry clock');
    }
    return now;
  }

  Future<_Budget> _load(int now) async {
    final expected = await readExpected();
    final raw = await read();
    if (raw == null) {
      if (expected) throw StateError('Expected retry state missing');
      final state = _Budget(0, now, 0);
      await _persist(state);
      return state;
    }
    final state = _Budget.parse(raw);
    if (now < state.last) throw StateError('Retry clock moved backwards');
    if (!expected) {
      await markExpected();
      if (!await readExpected()) throw StateError('Retry marker unconfirmed');
    }
    return state;
  }

  bool _blocked(_Budget state, int now) =>
      now < state.until ||
      (_localDeadline != null && monotonicNow() < _localDeadline!);

  Future<bool> blocked() async {
    final now = _now();
    return _blocked(await _load(now), now);
  }

  /// Persist a consumed attempt BEFORE running password verification, so
  /// killing the app during KDF or before failure handling cannot refund it.
  /// The fifth submission is permitted; subsequent ones wait 30 seconds.
  Future<bool> reserve() async {
    final now = _now();
    final state = await _load(now);
    if (_blocked(state, now)) return false;
    final count = (state.count == maxAttempts ? 0 : state.count) + 1;
    final until = count == maxAttempts ? now + cooldownMillis : 0;
    if (until != 0) {
      _localDeadline = monotonicNow() + const Duration(milliseconds: cooldownMillis);
    }
    await _persist(_Budget(count, now, until));
    return true;
  }

  /// Only after a successful password comparison in the current session.
  Future<void> succeeded() async {
    final now = _now();
    await _load(now);
    await _persist(_Budget(0, now, 0));
    _localDeadline = null;
  }
}

class _Budget {
  const _Budget(this.count, this.last, this.until);
  final int count;
  final int last;
  final int until;

  String encode() => 'retry-v1:$count:$last:$until';

  static _Budget parse(String raw) {
    if (raw.length > 64) throw StateError('Invalid retry state');
    final parts = raw.split(':');
    if (parts.length != 4 || parts[0] != 'retry-v1') {
      throw StateError('Invalid retry state');
    }
    final count = int.tryParse(parts[1]);
    final last = int.tryParse(parts[2]);
    final until = int.tryParse(parts[3]);
    if (count == null || last == null || until == null ||
        count < 0 || count > PersistentPasswordAttempts.maxAttempts ||
        last < 0 || last > PersistentPasswordAttempts._maxMillis -
            PersistentPasswordAttempts.cooldownMillis ||
        until != (count == PersistentPasswordAttempts.maxAttempts
            ? last + PersistentPasswordAttempts.cooldownMillis : 0)) {
      throw StateError('Invalid retry state');
    }
    final state = _Budget(count, last, until);
    if (state.encode() != raw) throw StateError('Noncanonical retry state');
    return state;
  }
}
