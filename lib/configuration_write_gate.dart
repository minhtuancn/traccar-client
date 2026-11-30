/// FIFO owner for local configuration writes within the main Dart isolate.
/// A failed write propagates to its caller but never poisons later requests.
/// This is not a durable transaction, a cross-isolate lock or authorization.
class ConfigurationWriteGate {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}
