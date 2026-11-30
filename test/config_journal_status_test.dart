import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/config_journal_status.dart';

void main() {
  test('journal status decodes only explicit native states', () {
    expect(ConfigJournalStatus.parse('absent'), ConfigJournalStatus.absent);
    expect(ConfigJournalStatus.parse('empty'), ConfigJournalStatus.empty);
    expect(ConfigJournalStatus.parse('pending'), ConfigJournalStatus.pending);
    for (final value in [null, false, 0, {}, 'ok', 'unknown']) {
      expect(ConfigJournalStatus.parse(value), ConfigJournalStatus.unknown);
    }
  });
}
