import 'config_journal_status.dart';

/// Best-effort observation before startup writes, not an atomic native lock.
/// A hold never initializes preferences or replaces SDK configuration.
Future<void> initializeStartupConfiguration({
  required Future<void> Function() initializePreferences,
  required Future<void> Function() initializeSdk,
  Future<void> Function() requireClear = ConfigRecoveryGuard.requireClear,
}) async {
  await requireClear();
  await initializePreferences();
  // The first observation does not authorize subsequent SDK writes if the
  // journal has changed while preferences were being initialized.
  await requireClear();
  await initializeSdk();
}
