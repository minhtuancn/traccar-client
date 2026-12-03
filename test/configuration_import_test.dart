import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/configuration_import.dart';

void main() {
  const server = 'https://gps.example.invalid/';
  Map<String, Object> parse(String value) => ConfigurationImport.parse(
    Uri.parse(value), currentUrl: server, currentId: 'test-device',
  );
  test('approved tuning is typed and immutable', () {
    final values = parse('org.traccar.client://config?interval=30&adaptive_tracking=true&sync_mode=batch');
    expect(values, {'interval': 30, 'adaptive_tracking': true, 'sync_mode': 'batch'});
    expect(() => values['interval'] = 60, throwsUnsupportedError);
  });
  test('existing destination may be repeated but never changed', () {
    expect(parse('${server}?interval=30&id=test-device'), {'interval': 30});
    expect(parse('org.traccar.client://config?interval=30&url=${Uri.encodeComponent(server)}'), {'interval': 30});
    for (final input in [
      'https://foreign.invalid/?interval=30',
      'http://gps.example.invalid/?interval=30',
      'org.traccar.client://config?interval=30&id=other',
      'org.traccar.client://config?interval=30&url=https://foreign.invalid/',
      'org.traccar.client://action/start?interval=30',
    ]) {
      expect(() => parse(input), throwsFormatException);
    }
  });
  test('invalid values, duplicate parameters and protected keys fail entirely', () {
    for (final query in [
      'interval=1', 'interval=30%0A', 'interval=30&interval=60', 'interval=999999999999',
      'interval=30&password=x', 'interval=30&buffer=false',
      'interval=30&tracking=true', 'adaptive_tracking=1',
      'accuracy=highest', 'heartbeat=0', 'sync_mode=unknown',
      'id=test-device', 'interval=30#fragment',
    ]) {
      expect(() => parse('org.traccar.client://config?$query'), throwsFormatException);
    }
  });
  test('review rejects changed identity and changed baseline', () {
    final review = ConfigurationImportReview(id: 'test-device', url: server,
      settings: {'interval': 60}, baseline: {'interval': 30});
    expect(review.matches(currentId: 'test-device', currentUrl: server, current: {'interval': 30}), isTrue);
    expect(review.matches(currentId: 'other', currentUrl: server, current: {'interval': 30}), isFalse);
    expect(review.matches(currentId: 'test-device', currentUrl: server, current: {'interval': 45}), isFalse);
    expect(review.matches(currentId: 'test-device', currentUrl: server, current: {}), isFalse);
  });
}
