import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

typedef PasswordDeriver = Future<List<int>> Function(String password, List<int> salt);

/// Versioned, bounded record. A disabled credential is an explicit record,
/// never inferred from a missing Secure Storage key.
class PasswordVerifier {
  static const iterations = 600000;
  static const disabledRecord = 'disabled-v2';
  static const _prefix = 'pbkdf2-sha256-v1';
  PasswordVerifier._(this.record, this._salt, this._digest);
  final String record;
  final List<int>? _salt;
  final List<int>? _digest;

  bool get disabled => _digest == null;

  static Future<List<int>> derive(String password, List<int> salt) =>
      Isolate.run(() async {
        final algorithm = Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: iterations,
          bits: 256,
        );
        final key = await algorithm.deriveKey(
          secretKey: SecretKey(utf8.encode(password)), nonce: salt,
        );
        return key.extractBytes();
      });

  static PasswordVerifier parse(String value) {
    if (value == disabledRecord) return PasswordVerifier._(value, null, null);
    final pieces = value.split(':');
    if (value.length > 120 || pieces.length != 4 ||
        pieces[0] != _prefix || pieces[1] != '$iterations') {
      throw const FormatException('Invalid credential verifier');
    }
    final salt = base64Url.decode(pieces[2]);
    final digest = base64Url.decode(pieces[3]);
    if (salt.length != 16 || digest.length != 32 ||
        base64Url.encode(salt) != pieces[2] ||
        base64Url.encode(digest) != pieces[3]) {
      throw const FormatException('Invalid credential verifier');
    }
    return PasswordVerifier._(value, salt, digest);
  }

  static Future<PasswordVerifier> create(String password,
      {PasswordDeriver deriver = derive}) async {
    if (password.isEmpty) return parse(disabledRecord);
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final digest = await deriver(password, salt);
    if (digest.length != 32) throw StateError('Invalid derived key length');
    return parse('$_prefix:$iterations:${base64Url.encode(salt)}:${base64Url.encode(digest)}');
  }

  Future<bool> matches(String password, {PasswordDeriver deriver = derive}) async {
    if (disabled) return password.isEmpty;
    if (password.isEmpty) return false;
    final actual = await deriver(password, _salt!);
    final expected = _digest!;
    if (actual.length != expected.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= actual[i] ^ expected[i];
    }
    return difference == 0;
  }
}
