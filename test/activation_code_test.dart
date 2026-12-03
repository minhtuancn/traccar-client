import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/activation_code.dart';

void main() {
  final code = List.filled(43, 'a').join();
  test('accepts only the existing provisioning opaque code format', () {
    expect(ActivationCode.parse(code), code);
    final mixed = 'A_-0${code.substring(4)}';
    expect(ActivationCode.parse(mixed), mixed);
  });
  test('rejects URLs, whitespace, embedded newline and alternate lengths', () {
    for (final invalid in [null, '', 'https://gps.go7s.net/?code=$code',
      'org.traccar.client://enroll?code=$code', '$code\n', ' $code',
      code.substring(1), '${code}x', '${code.substring(1)}!']) {
      expect(ActivationCode.parse(invalid), isNull);
    }
  });
}
