import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';

import 'configuration_write_gate.dart';
import 'configured_settings_reader.dart';
import 'preferences.dart';

enum ConfigConsistencyStatus {
  matched,
  different,
  unknown;

  /// Compare complete configured snapshots, not effective GPS cadence.
  static ConfigConsistencyStatus compare(
    Map<String, Object?>? preferences,
    Map<String, Object?>? sdk,
  ) {
    try {
      final local = ConfiguredSettingsReader.parse(preferences);
      final native = ConfiguredSettingsReader.parse(sdk);
      return local.entries.every((entry) => native[entry.key] == entry.value)
          ? matched
          : different;
    } on FormatException {
      return unknown;
    }
  }

  /// Do not invent defaults for missing preference observations. Legacy
  /// installations may legitimately have missing keys; report unknown.
  static const _keys = {
    Preferences.accuracy, Preferences.distance, Preferences.interval,
    Preferences.heartbeat, Preferences.adaptiveTracking, Preferences.syncMode,
    Preferences.syncBatchSize, Preferences.syncBatchInterval,
    Preferences.heartbeatMaxAge,
  };

  // Use the same persisted Android backend as Preferences but do not reload
  // its shared mutable cache while another feature is reading/writing it.
  static Future<Map<String, Object?>> _localSnapshot() =>
      SharedPreferencesAsync(
        options: SharedPreferencesAsyncAndroidOptions(
          backend: SharedPreferencesAndroidBackendLibrary.SharedPreferences,
        ),
      ).getAll(allowList: _keys);

  /// Read twice around native readback to reject locally unstable snapshots.
  /// This is point-in-time diagnostic evidence, not cross-isolate locking.
  static Future<ConfigConsistencyStatus> read() async {
    if (!Platform.isAndroid) return unknown;
    final gate = ConfigurationWriteGate.shared;
    if (gate.isBusy) return unknown;
    try {
      final epoch = gate.observationEpoch;
      final before = await _localSnapshot();
      if (gate.isBusy || gate.observationEpoch != epoch) return unknown;
      final sdk = await ConfiguredSettingsReader.read();
      final after = await _localSnapshot();
      if (gate.isBusy || gate.observationEpoch != epoch) return unknown;
      if (compare(before, after) != matched) return unknown;
      return compare(after, sdk);
    } catch (_) {
      return unknown;
    }
  }
}
