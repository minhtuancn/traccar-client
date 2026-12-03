import 'remote_config_policy.dart';

/// Pure, read-only plan for an eventual explicit consent UI. No preference
/// writes, SDK calls, credentials, device ID or network access.
class RemoteConfigPreview {
  RemoteConfigPreview._(this.revision, this.changes);

  final int revision;
  final Map<String, ({Object? before, Object after})> changes;

  static RemoteConfigPreview create(
    Object? payload,
    int currentRevision,
    Map<String, Object?> localSettings,
  ) {
    final validated = RemoteConfigPolicy.validate(payload, currentRevision);
    final changes = <String, ({Object? before, Object after})>{};
    for (final entry in validated.settings.entries) {
      final before = localSettings[entry.key];
      if (before != entry.value) {
        changes[entry.key] = (before: before, after: entry.value);
      }
    }
    return RemoteConfigPreview._(validated.revision, Map.unmodifiable(changes));
  }
}
