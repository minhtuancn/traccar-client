/// Shared source for fresh-install defaults. Legacy missing-field fallbacks
/// are explicit and unchanged until a reviewed migration is available.
abstract final class TrackingDefaults {
  static const serverUrl = 'https://gps.go7s.net/';
  static const accuracy = 'high';
  static const interval = 30;
  static const distance = 25;
  static const heartbeat = 300;
  static const angle = 0;
  static const buffer = true;
  static const wakeLock = false;
  static const stopDetection = true;
  static const preferPlatformProviders = false;
  static const adaptiveTracking = true;
  static const syncMode = 'instant';
  static const syncBatchSize = 25;
  static const syncBatchInterval = 60;
  static const heartbeatMaxAge = 300;

  // Historical SDK fallback for an existing installation with missing keys.
  // Do not silently change behavior of previously installed devices.
  static const legacyMissingDistance = 75;
  static const legacyMissingInterval = 300;
  static const legacyMissingHeartbeat = 0;
}
