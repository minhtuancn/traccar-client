/// FIFO owner for local configuration writes within the main Dart isolate.
/// A failed write propagates to its caller but never poisons later requests.
/// Stop has an independent priority path. This is not a durable transaction,
/// a native/cross-isolate lock or authorization.
class ConfigurationWriteGate {
  static final shared = ConfigurationWriteGate();

  Future<void> _tail = Future<void>.value();
  Future<void> _stopTail = Future<void>.value();
  int _pending = 0;
  int _pendingStops = 0;
  int _stopEpoch = 0;
  int _observationEpoch = 0;

  bool get isBusy => _pending != 0 || _pendingStops != 0;
  int get observationEpoch => _observationEpoch;
  int get stopEpoch => _stopEpoch;

  Future<T> run<T>(Future<T> Function() operation) {
    _observationEpoch++;
    _pending++;
    final result = _tail.then((_) async {
      // Never begin a new write during an already requested stop.
      while (_pendingStops > 0) {
        await _stopTail;
      }
      return operation();
    }).whenComplete(() => _pending--);
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  /// Do not defer a Start request behind a configuration write or Stop.
  /// If Stop races an already executing Start, reassert the same Stop
  /// after Start finishes, before releasing ownership to another writer.
  Future<bool> runStart({
    required Future<void> Function() start,
    required Future<void> Function() stop,
    int? expectedStopEpoch,
  }) {
    if (_pending != 0 || _pendingStops != 0 ||
        (expectedStopEpoch != null && expectedStopEpoch != _stopEpoch)) {
      return Future.value(false);
    }
    final epoch = _stopEpoch;
    return run(() async {
      if (epoch != _stopEpoch) return false;
      try {
        await start();
      } finally {
        if (epoch != _stopEpoch) {
          await runStop(stop);
        }
      }
      return epoch == _stopEpoch;
    });
  }

  /// Never wait behind configuration or an in-flight Start. Serializes only
  /// Stop callbacks with each other and invalidates older Start requests.
  Future<void> runStop(Future<void> Function() operation) {
    _observationEpoch++;
    _stopEpoch++;
    _pendingStops++;
    final result = _stopTail.then((_) => operation())
        .whenComplete(() => _pendingStops--);
    _stopTail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}
