import 'configured_settings_reader.dart';
import 'remote_config_review.dart';

/// A synthetic adapter must supply all observations. Unknown safety state
/// must be false. No production adapter, network, ACK or tracking API is wired.
class ConfigTransactionObservation {
  ConfigTransactionObservation({
    required this.epoch,
    required this.revision,
    required this.consent,
    required this.explicitlyStopped,
    required this.protectedStateUnchanged,
    required Map<String, Object?>? preferences,
    required Map<String, Object?>? sdk,
  }) : preferences = preferences == null ? null : Map.unmodifiable(preferences),
       sdk = sdk == null ? null : Map.unmodifiable(sdk);

  final int epoch;
  final int revision;
  final bool consent;
  final bool explicitlyStopped;
  // Adapter must independently verify identity, URL, queue and tracking
  // invariants against its initial capture, without exporting those values.
  final bool protectedStateUnchanged;
  final Map<String, Object?>? preferences;
  final Map<String, Object?>? sdk;
}

class ConfigPendingIntent {
  ConfigPendingIntent._(this.epoch, this.baseRevision, this.revision,
      this.baseline, this.patch);

  final int epoch;
  final int baseRevision;
  final int revision;
  final Map<String, Object> baseline;
  final Map<String, Object> patch;
  Map<String, Object> get target => Map.unmodifiable({...baseline, ...patch});
}

/// Only a future separately reviewed durable adapter may implement this.
/// stage must reject an existing pending record and persist before returning.
/// Writes must modify only the provided patch, not unrelated settings.
abstract interface class ConfigTransactionPort {
  Future<ConfigTransactionObservation> observe();
  Future<void> stage(ConfigPendingIntent intent);
  Future<void> writePreferences(Map<String, Object> patch);
  Future<void> writeSdk(Map<String, Object> patch);
}

enum ConfigTransactionOutcome {
  rejected,
  noChange,
  recoveryRequired,
  targetObserved,
}

/// Isolated reference orchestration. Caller must own ALL writers and scope
/// transitions before invoking. The current app does not meet that requirement.
/// Never clears the journal, commits a revision, rolls back blindly, or ACKs.
class ConfigTransactionCoordinator {
  static const _max = 9007199254740991;

  static bool _safe(ConfigTransactionObservation o, int epoch, int revision) =>
      epoch >= 0 && epoch <= _max &&
      revision >= 0 && revision <= _max &&
      o.epoch == epoch && o.revision == revision &&
      o.consent && o.explicitlyStopped && o.protectedStateUnchanged;

  static bool _same(Map<String, Object> expected, Map<String, Object?>? raw) {
    try {
      final observed = ConfiguredSettingsReader.parse(raw);
      return expected.length == observed.length &&
          expected.entries.every((e) => observed[e.key] == e.value);
    } on FormatException {
      return false;
    }
  }

  static Future<ConfigTransactionOutcome> execute({
    required RemoteConfigReview review,
    required bool userApproved,
    required ConfigTransactionPort port,
  }) async {
    var stageAttempted = false;
    try {
      final first = await port.observe();
      final patch = review.confirm(
        userApproved: userApproved,
        managementConsent: first.consent,
        currentRevision: first.revision,
        scopeEpoch: first.epoch,
        localSettings: first.preferences ?? const {},
      );
      if (patch == null ||
          !_safe(first, first.epoch, first.revision) ||
          review.preview.revision <= first.revision ||
          review.preview.revision > _max) {
        return ConfigTransactionOutcome.rejected;
      }
      final baseline = ConfiguredSettingsReader.parse(first.preferences);
      if (!_same(baseline, first.sdk)) return ConfigTransactionOutcome.rejected;
      final intent = ConfigPendingIntent._(first.epoch, first.revision,
          review.preview.revision, baseline, Map.unmodifiable(patch));
      final target = intent.target;
      if (_same(baseline, target)) return ConfigTransactionOutcome.noChange;

      // A stage exception can be ambiguous (commit followed by lost response).
      // From here on, do not retry or discard automatically.
      stageAttempted = true;
      await port.stage(intent);
      final beforeWrite = await port.observe();
      if (!_safe(beforeWrite, intent.epoch, intent.baseRevision) ||
          !_same(baseline, beforeWrite.preferences) ||
          !_same(baseline, beforeWrite.sdk)) {
        return ConfigTransactionOutcome.recoveryRequired;
      }
      await port.writePreferences(intent.patch);
      final beforeSdk = await port.observe();
      if (!_safe(beforeSdk, intent.epoch, intent.baseRevision) ||
          !_same(target, beforeSdk.preferences) ||
          !_same(baseline, beforeSdk.sdk)) {
        return ConfigTransactionOutcome.recoveryRequired;
      }
      await port.writeSdk(intent.patch);
      final after = await port.observe();
      if (!_safe(after, intent.epoch, intent.baseRevision) ||
          !_same(target, after.preferences) || !_same(target, after.sdk)) {
        return ConfigTransactionOutcome.recoveryRequired;
      }
      return ConfigTransactionOutcome.targetObserved;
    } on Exception {
      return stageAttempted ? ConfigTransactionOutcome.recoveryRequired
          : ConfigTransactionOutcome.rejected;
    } on StateError {
      return stageAttempted ? ConfigTransactionOutcome.recoveryRequired
          : ConfigTransactionOutcome.rejected;
    } finally {
      review.cancel();
    }
  }
}
