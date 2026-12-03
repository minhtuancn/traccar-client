import 'remote_config_policy.dart';

/// Only tuning is importable. Enrollment or a separate reviewed identity
/// migration owns device ID and ingestion URL changes.
class ConfigurationImport {
  static const _integers = {
    'interval', 'distance', 'heartbeat', 'sync_batch_size',
    'sync_batch_interval', 'heartbeat_max_age',
  };
  static const _strings = {'accuracy', 'sync_mode'};

  static Map<String, Object> parse(Uri uri, {
    required String? currentUrl,
    required String? currentId,
  }) {
    const invalid = FormatException('Invalid configuration import');
    if (uri.toString().length > 2048 || uri.hasFragment ||
        uri.userInfo.isNotEmpty || !uri.hasQuery) throw invalid;
    final custom = uri.scheme == 'org.traccar.client' &&
        uri.host == 'config' && !uri.hasPort &&
        (uri.path.isEmpty || uri.path == '/');
    final https = uri.scheme == 'https' && uri.host.isNotEmpty &&
        uri.replace(query: '').toString().replaceFirst(RegExp(r'\?$'), '') == currentUrl;
    if (!custom && !https) throw invalid;

    final settings = <String, dynamic>{};
    for (final entry in uri.queryParametersAll.entries) {
      if (entry.value.length != 1) throw invalid;
      final value = entry.value.single;
      if (entry.key == 'url' || entry.key == 'id') {
        if (value != (entry.key == 'url' ? currentUrl : currentId)) throw invalid;
      } else if (_integers.contains(entry.key)) {
        if (RegExp(r'^[0-9]{1,10}$').stringMatch(value) != value) throw invalid;
        settings[entry.key] = int.parse(value);
      } else if (_strings.contains(entry.key)) {
        settings[entry.key] = value;
      } else if (entry.key == 'adaptive_tracking') {
        if (value != 'true' && value != 'false') throw invalid;
        settings[entry.key] = value == 'true';
      } else {
        throw invalid;
      }
    }
    return RemoteConfigPolicy.validate({
      'schema': 1, 'revision': 1, 'settings': settings,
    }, 0).settings;
  }
}

/// Immutable review bound to the identity and current values. A stale review
/// must not silently overwrite a concurrent local change.
class ConfigurationImportReview {
  ConfigurationImportReview({
    required this.id, required this.url,
    required Map<String, Object> settings,
    required Map<String, Object?> baseline,
  }) : settings = Map.unmodifiable(settings),
       baseline = Map.unmodifiable(baseline);

  final String? id;
  final String? url;
  final Map<String, Object> settings;
  final Map<String, Object?> baseline;

  bool matches({
    required String? currentId, required String? currentUrl,
    required Map<String, Object?> current,
  }) => id == currentId && url == currentUrl &&
      settings.keys.every((key) => baseline.containsKey(key) &&
          current.containsKey(key) && baseline[key] == current[key]);
}
