import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'activation_code.dart';
import 'admin_authorization.dart';
import 'config_journal_status.dart';
import 'password_service.dart';
import 'client_policy_service.dart';
import 'configuration_service.dart';
import 'geolocation_service.dart';
import 'preferences.dart';
import 'push_service.dart';

class ProvisioningService {
  static final Uri endpoint = Uri.parse('https://gps-api.go7s.net/v1/enroll');
  static const String gpsUrl = 'https://gps.go7s.net/';
  static const _storage = FlutterSecureStorage();
  static const _installationKey = 'zalgps_enrollment_installation';
  static const _deviceInfo = MethodChannel('zalgps/device_info');

  static Future<String> _installationId() async {
    final existing = await _storage.read(key: _installationKey);
    if (existing != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(existing)) {
      return existing;
    }
    final random = Random.secure();
    final id = List.generate(16, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    await _storage.write(key: _installationKey, value: id);
    return id;
  }

  // Never accept an arbitrary server URL or an arbitrary existing device ID.
  static Map<String, dynamic> validateResponse(
    Object? value, {
    String? expectedExistingId,
  }) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid enrollment response');
    }
    final id = value['deviceId'];
    final name = value['name'];
    if (id is! String ||
        (expectedExistingId == null
            ? !RegExp(r'^zg-[a-f0-9]{32}$').hasMatch(id)
            : id != expectedExistingId) ||
        name is! String ||
        name.isEmpty ||
        name.length > 100 ||
        value['serverUrl'] != gpsUrl) {
      throw const FormatException('Invalid enrollment response');
    }
    return <String, dynamic>{'id': id, 'name': name};
  }

  static bool _enrolling = false;

  static Future<String> enroll(String code, {bool linkExisting = false,
      required AdminGrant grant, required int expectedStopEpoch}) async {
    if (_enrolling) throw StateError('Enrollment already in progress');
    _enrolling = true;
    try {
      return await _enroll(code, linkExisting: linkExisting, grant: grant,
          expectedStopEpoch: expectedStopEpoch);
    } finally {
      _enrolling = false;
      PasswordService.revoke(grant);
    }
  }

  static Future<String> _enroll(String code, {required bool linkExisting,
      required AdminGrant grant, required int expectedStopEpoch}) async {
    PasswordService.require(grant, AdminScope.enrollment);
    await ClientPolicyService.requireFields([Preferences.id, Preferences.url]);
    await ConfigRecoveryGuard.requireClear();
    final currentId = Preferences.instance.getString(Preferences.id);
    final currentUrl = Preferences.instance.getString(Preferences.url);
    final existingId = linkExisting ? currentId : null;
    if (!Platform.isAndroid ||
        (linkExisting
            ? existingId == null || !RegExp(r'^[A-Za-z0-9_.:-]{1,128}$').hasMatch(existingId) || currentUrl != gpsUrl
            : !Preferences.canEnroll) ||
        await GeolocationService.tracker.isTracking()) {
      throw StateError('Enrollment is only available before manual tracking');
    }
    if (ActivationCode.parse(code) == null) {
      throw const FormatException('Invalid activation code');
    }
    final model = await _deviceInfo.invokeMethod<String>('model') ?? 'Android';
    final installation = await _installationId();
    PasswordService.require(grant, AdminScope.enrollment);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(endpoint).timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      await ClientPolicyService.requireFields([Preferences.id, Preferences.url]);
      await ConfigRecoveryGuard.requireClear();
      if (expectedStopEpoch != GeolocationService.stopEpoch ||
          currentId != Preferences.instance.getString(Preferences.id) ||
          currentUrl != Preferences.instance.getString(Preferences.url) ||
          (!linkExisting && !Preferences.canEnroll) ||
          await GeolocationService.tracker.isTracking()) {
        throw StateError('Enrollment authorization or configuration changed');
      }
      PasswordService.require(grant, AdminScope.enrollment);
      request.write(jsonEncode({
        'activationCode': code,
        'installationId': installation,
        'model': model,
        if (linkExisting) 'existingDeviceId': existingId,
      }));
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Enrollment rejected (${response.statusCode})');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        bytes.addAll(chunk);
        if (bytes.length > 8192) throw const FormatException('Response too large');
      }
      final registration = validateResponse(
        jsonDecode(utf8.decode(bytes)), expectedExistingId: existingId,
      );
      // Recheck the local identity and eligibility under the same write owner
      // as manual/QR/managed edits, after the network request has completed.
      final name = registration['name'] as String;
      await ConfigurationService.finalizeEnrollment(
        grant: grant,
        expectedStopEpoch: expectedStopEpoch,
        expectedId: currentId,
        expectedUrl: currentUrl,
        registeredId: registration['id'] as String,
        registeredName: name,
        registeredUrl: gpsUrl,
        linkExisting: linkExisting,
      );
      unawaited(PushService.refreshRegistration());
      return name;
    } finally {
      client.close(force: true);
    }
  }
}
