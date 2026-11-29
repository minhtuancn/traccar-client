import 'remote_config_policy.dart';
import 'remote_config_preview.dart';

/// In-memory, read-only review session for a future consent UI.
/// A successful check is not an applied ACK and performs no writes.
/// The eventual persistence transaction must repeat these preconditions.
class RemoteConfigReview {
  RemoteConfigReview._(this.preview, this._baseRevision, this._scopeEpoch,
      this._baseline, this._proposed);

  final RemoteConfigPreview preview;
  final int _baseRevision;
  final int _scopeEpoch;
  final Map<String, Object?> _baseline;
  final Map<String, Object> _proposed;
  bool _closed = false;

  bool get isClosed => _closed;

  static RemoteConfigReview begin(
    Object? payload, {
    required int currentRevision,
    required int scopeEpoch,
    required bool managementConsent,
    required Map<String, Object?> localSettings,
  }) {
    if (!managementConsent || scopeEpoch < 0) {
      throw StateError('Configuration review unavailable');
    }
    final validated = RemoteConfigPolicy.validate(payload, currentRevision);
    final baseline = <String, Object?>{
      for (final key in validated.settings.keys) key: localSettings[key],
    };
    // Keep snapshots of all requested fields, including unchanged values.
    final frozen = <String, dynamic>{
      'schema': 1,
      'revision': validated.revision,
      'settings': Map<String, dynamic>.of(validated.settings),
    };
    return RemoteConfigReview._(
      RemoteConfigPreview.create(frozen, currentRevision, baseline),
      currentRevision,
      scopeEpoch,
      Map.unmodifiable(baseline),
      Map.unmodifiable(validated.settings),
    );
  }

  /// Consume the review, even on failure. Re-open it for a new decision.
  /// scopeEpoch must change on identity/assignment/consent changes.
  Map<String, Object>? confirm({
    required bool userApproved,
    required bool managementConsent,
    required int currentRevision,
    required int scopeEpoch,
    required Map<String, Object?> localSettings,
  }) {
    if (_closed) return null;
    _closed = true;
    if (!userApproved || !managementConsent ||
        currentRevision != _baseRevision || scopeEpoch != _scopeEpoch) {
      return null;
    }
    for (final entry in _baseline.entries) {
      if (localSettings[entry.key] != entry.value) return null;
    }
    return _proposed;
  }

  void cancel() => _closed = true;
}
