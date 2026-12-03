import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/client_policy.dart';

void main() {
  test('OS observation locks only selected fields', () {
    final p = ClientPolicy.parse({
      'deviceOwner': false, 'profileOwner': false,
      'locks': {'id': true, 'url': true, 'interval': false},
    });
    expect(p.availability, PolicyAvailability.observed);
    expect(p.deviceOwner, isFalse);
    expect(p.lockedFields, {'id', 'url'});
    expect(p.permits(['interval']), isTrue);
    expect(p.permits(['interval', 'url']), isFalse);
    expect(() => p.require(['id']), throwsA(isA<ConfigurationPolicyDenied>()));
    expect(p.permits(['tracking']), isFalse);
  });
  test('no observed locks is not a claim of device ownership', () {
    final p = ClientPolicy.parse({
      'deviceOwner': false, 'profileOwner': false, 'locks': <String,bool>{},
    });
    expect(p.permits(ClientPolicy.fields), isTrue);
    expect(p.deviceOwner, isFalse);
    expect(p.profileOwner, isFalse);
  });
  test('unknown and malformed data deny Android configuration edits', () {
    for (final raw in <Map<String,Object?>?>[
      null, {}, {'deviceOwner': true, 'profileOwner': false, 'locks': {'id': 'false'}},
      {'deviceOwner': false, 'profileOwner': false, 'locks': {'tracking': true}},
    ]) {
      final p = ClientPolicy.parse(raw);
      expect(p.availability, PolicyAvailability.unavailable);
      expect(p.permits(['id']), isFalse);
    }
  });
  test('unsupported platform retains existing local authorization behavior', () {
    final p = ClientPolicy.unsupported();
    expect(p.availability, PolicyAvailability.unsupported);
    expect(p.permits(['url']), isTrue);
    expect(p.permits(['tracking']), isFalse);
  });
}
