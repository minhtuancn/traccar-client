import 'package:flutter/services.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart';

import 'configuration_write_gate.dart';
import 'explicit_stop.dart';
import 'config_journal_status.dart';
import 'admin_authorization.dart';
import 'password_service.dart';

import 'enhanced_tracking_service.dart';
import 'tracking_watchdog.dart';
import 'preferences.dart';

class GeolocationService {
  static final tracker = TraccarClientSdk();

  static Future<void> init(Config config) async {
    await tracker.init(config);
    await EnhancedTrackingService.apply();
  }

  static Future<void> setConfig(Config config) async {
    await tracker.setConfig(config);
    await EnhancedTrackingService.apply();
  }

  static int get stopEpoch => ConfigurationWriteGate.shared.stopEpoch;

  static Future<void> start({required AdminGrant grant, required int expectedStopEpoch}) async {
    final started = await ConfigurationWriteGate.shared.runStart(
      expectedStopEpoch: expectedStopEpoch,
      start: () async {
        try {
          await ConfigRecoveryGuard.requireClear();
        } on ConfigRecoveryHold {
          throw PlatformException(code: 'configuration_recovery_hold');
        }
        if (expectedStopEpoch != stopEpoch) {
          throw PlatformException(code: 'tracking_transition_busy');
        }
        if (!PasswordService.valid(grant, AdminScope.start)) {
          throw PlatformException(code: 'tracking_authorization_expired');
        }
        PasswordService.require(grant, AdminScope.start, consume: true);
        await _start();
      },
      stop: _stop,
    );
    if (!started) {
      throw PlatformException(code: 'tracking_transition_busy',
          message: 'Tracking start interrupted or configuration busy');
    }
  }

  static Future<void> _start() async {
    await tracker.start();
    await Preferences.disableEnrollment();
    await Preferences.instance.setBool(Preferences.locationCommandsAllowed, true);
    try {
      await TrackingWatchdog.arm();
    } catch (_) {
      // Tracking remains valid even if the optional app-layer watchdog bridge
      // is unavailable. The SDK foreground service/boot recovery still apply.
    }
  }

  static Future<void> requestPosition({String? alarm}) async {
    if (alarm == null) {
      await tracker.requestPosition();
    } else {
      await tracker.requestPosition(alarm: alarm);
    }
    await Preferences.disableEnrollment();
  }

  static Future<void> stop() {
    PasswordService.invalidateForStop();
    return ConfigurationWriteGate.shared.runStop(_stop);
  }

  static Future<void> _stop() async {
    final outcome = await executeExplicitStop(
      stopNative: () async { await tracker.stop(); },
      disableCommands: () async {
        await Preferences.instance.setBool(Preferences.locationCommandsAllowed, false);
      },
      cancelWatchdog: () async { await TrackingWatchdog.cancel(); },
    );
    switch (outcome) {
      case ExplicitStopOutcome.stopped:
        return;
      case ExplicitStopOutcome.cleanupIncomplete:
        throw PlatformException(code: 'tracking_stop_cleanup_incomplete');
      case ExplicitStopOutcome.nativeUnconfirmed:
        throw PlatformException(code: 'tracking_stop_unconfirmed');
    }
  }
}
